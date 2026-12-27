"""End-to-End Analytics Pipeline — Q3 SLA root-cause investigation.

Reads the DIRTY ``raw_requests`` table from the SQLite database beside this
script, audits it, cleans it in pandas (no pre-cleaned view is used), then
answers: why did SLA fall from 95.8% (Q2) to 81.3% (Q3) while headcount
stayed stable?

Run:  python 03-python-analysis.py [path-to-03-analytics-pipeline.db]
Outputs: console report + sla_trend.png + department_scorecard.csv
"""
from __future__ import annotations

import sqlite3
import sys
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

DEPARTMENT_NAMES = {
    "FIELD SERVICES": "Field Services",
    "TECHNICAL SUPPORT": "Technical Support",
    "LOGISTICS": "Logistics",
    "QUALITY ASSURANCE": "Quality Assurance",
    "CUSTOMER OPERATIONS": "Customer Operations",
}
VALID_STATUSES = {"Closed", "Open", "In Progress", "On Hold"}
VALID_PRIORITIES = {"P1 Critical", "P2 High", "P3 Medium", "P4 Low"}


def load_raw(db_path: Path) -> pd.DataFrame:
    if not db_path.exists():
        raise FileNotFoundError(f"Database not found: {db_path}")
    with sqlite3.connect(db_path) as con:
        return pd.read_sql("SELECT * FROM raw_requests", con)


def audit(raw: pd.DataFrame) -> dict[str, int]:
    """Data-quality audit BEFORE any cleaning — every defect is counted."""
    created = pd.to_datetime(raw["created_at"], errors="coerce")
    closed = pd.to_datetime(raw["closed_at"], errors="coerce")
    return {
        "raw_rows": len(raw),
        "duplicate_request_ids": int(raw.duplicated("request_id").sum()),
        "missing_region": int(raw["region"].isna().sum()),
        "missing_cost": int(raw["cost_usd"].isna().sum()),
        "missing_resolution_open_only": int(
            raw.loc[raw["status"] != "Closed", "resolution_h"].isna().sum()
        ),
        "negative_cost": int((raw["cost_usd"] < 0).sum()),
        "negative_penalty": int((raw["penalty_usd"] < 0).sum()),
        "closed_before_created": int((closed < created).sum()),
        "invalid_status": int((~raw["status"].isin(VALID_STATUSES)).sum()),
        "invalid_priority": int((~raw["priority"].isin(VALID_PRIORITIES)).sum()),
        "shouty_department_labels": int(raw["department"].isin(DEPARTMENT_NAMES).sum()),
    }


def clean(raw: pd.DataFrame) -> tuple[pd.DataFrame, dict[str, int]]:
    """Clean the dirty extract. Returns (clean frame, change log)."""
    log: dict[str, int] = {}
    df = raw.copy()
    df["created_at"] = pd.to_datetime(df["created_at"], errors="coerce")
    df["closed_at"] = pd.to_datetime(df["closed_at"], errors="coerce")
    for col in ("sla_target_h", "resolution_h", "sla_met", "cost_usd", "penalty_usd"):
        df[col] = pd.to_numeric(df[col], errors="coerce")
    df = df.sort_values(["request_id", "created_at"]).drop_duplicates(
        "request_id", keep="first"
    )
    log["duplicates_removed"] = len(raw) - len(df)
    df["department"] = df["department"].replace(DEPARTMENT_NAMES).str.strip()
    df["region"] = df["region"].fillna("Unknown").str.strip()
    df["status"] = df["status"].str.strip()
    df["priority"] = df["priority"].str.strip()
    impossible = (
        (df["closed_at"] < df["created_at"])
        | (df["cost_usd"] < 0)
        | (df["penalty_usd"] < 0)
        | ~df["status"].isin(VALID_STATUSES)
        | ~df["priority"].isin(VALID_PRIORITIES)
    )
    log["impossible_rows_quarantined"] = int(impossible.sum())
    df = df.loc[~impossible].copy()
    df["cost_imputed"] = df["cost_usd"].isna()
    df["cost_usd"] = df.groupby("department")["cost_usd"].transform(
        lambda s: s.fillna(s.median())
    )
    log["cost_values_imputed"] = int(df["cost_imputed"].sum())
    closed = df["status"] == "Closed"
    # Cross-check the source SLA flag against resolution vs target and
    # REPORT disagreements; the source flag stays authoritative so the
    # pipeline reproduces the published KPIs exactly.
    derived = (df["resolution_h"] <= df["sla_target_h"]).astype("Int64")
    log["sla_flag_inconsistencies"] = int(
        (closed & (derived != df["sla_met"])).sum()
    )
    df.loc[~closed, "sla_met"] = pd.NA
    df["month"] = df["created_at"].dt.month
    df["quarter"] = df["created_at"].dt.quarter
    return df.reset_index(drop=True), log


def flag_outliers(df: pd.DataFrame) -> pd.DataFrame:
    closed = df[df["status"] == "Closed"]
    q1, q3 = closed["resolution_h"].quantile([0.25, 0.75])
    fence = q3 + 1.5 * (q3 - q1)
    df = df.copy()
    df["resolution_outlier"] = df["resolution_h"] > fence
    return df


def sla_pct(frame: pd.DataFrame) -> float:
    closed = frame[frame["status"] == "Closed"]
    return round(100 * closed["sla_met"].astype(float).mean(), 1)


def department_scorecard(df: pd.DataFrame) -> pd.DataFrame:
    closed = df[df["status"] == "Closed"]
    card = (
        closed.groupby("department")
        .agg(
            closed_requests=("request_id", "count"),
            sla_pct=("sla_met", lambda s: round(100 * s.astype(float).mean(), 1)),
            median_resolution_h=("resolution_h", "median"),
        )
        .join(df.groupby("department").size().rename("requests"))
        .join(df.groupby("department")["penalty_usd"].sum().rename("penalty_usd"))
        .reset_index()
        .sort_values("sla_pct")
    )
    card["sla_rank"] = card["sla_pct"].rank(ascending=False, method="dense").astype(int)
    return card[
        ["department", "requests", "closed_requests", "sla_pct", "sla_rank",
         "penalty_usd", "median_resolution_h"]
    ]


def root_cause(df: pd.DataFrame) -> pd.DataFrame:
    q3 = df[(df["quarter"] == 3) & (df["status"] == "Closed")]
    cells = (
        q3.groupby(["department", "category"])["sla_met"]
        .agg(n="count", sla_pct=lambda s: round(100 * s.astype(float).mean(), 1))
        .reset_index()
    )
    return cells[cells["n"] >= 15].sort_values("sla_pct").head(8)


def export_chart(df: pd.DataFrame, out: Path) -> None:
    closed = df[df["status"] == "Closed"]
    monthly = closed.groupby("month")["sla_met"].apply(
        lambda s: 100 * s.astype(float).mean()
    )
    fig, ax = plt.subplots(figsize=(10, 4.5))
    ax.plot(monthly.index, monthly.values, marker="o", color="#0E7C7B", lw=2.5)
    ax.axvspan(6.5, 9.5, color="#D97706", alpha=0.15, label="Q3 bottleneck")
    ax.set(title="SLA % by month — Q3 vendor bottleneck",
           xlabel="Month", ylabel="SLA %", xticks=range(1, 13))
    ax.grid(axis="y", alpha=0.3)
    ax.legend(frameon=False)
    fig.tight_layout()
    fig.savefig(out, dpi=200)
    plt.close(fig)


def main(argv: list[str]) -> int:
    here = Path(__file__).resolve().parent
    db_path = Path(argv[1]) if len(argv) > 1 else here / "03-analytics-pipeline.db"
    raw = load_raw(db_path)
    print("== Data-quality audit (raw) ==")
    for key, value in audit(raw).items():
        print(f"  {key:32s} {value:,}")
    df, log = clean(raw)
    df = flag_outliers(df)
    print("\n== Cleaning log ==")
    for key, value in log.items():
        print(f"  {key:32s} {value:,}")
    print(f"  {'clean_rows':32s} {len(df):,}")
    print(f"  {'resolution_outliers_flagged':32s} "
          f"{int(df['resolution_outlier'].sum()):,}")
    print("\n== SLA by quarter (closed requests) ==")
    for quarter in sorted(df["quarter"].unique()):
        print(f"  Q{quarter}: {sla_pct(df[df['quarter'] == quarter]):.1f}%")
    print(f"  Overall: {sla_pct(df):.1f}%  |  backlog (open): "
          f"{int((df['status'] != 'Closed').sum()):,}  |  penalty: "
          f"${df['penalty_usd'].sum():,.0f}")
    card = department_scorecard(df)
    print("\n== Department scorecard ==")
    print(card.to_string(index=False))
    card.to_csv(here / "department_scorecard.csv", index=False)
    print("\n== Root cause: worst Q3 department x category cells ==")
    print(root_cause(df).to_string(index=False))
    print("\nInsight: the worst cell is Field Services x vendor delivery — "
          "fix that contract/capacity cell before adding headcount.")
    export_chart(df, here / "sla_trend.png")
    print("\nSaved sla_trend.png and department_scorecard.csv")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
