"""Data Intelligence Lab — pandas analysis pipeline.

Loads the project SQLite database, cleans it, validates it, and prints a
management summary: SLA performance, backlog concentration, aging risk and
month-over-month trend. Run:  python 03-python-analysis.py [path-to-db]
"""
from __future__ import annotations

import sqlite3
import sys
from pathlib import Path

import pandas as pd

SLA_TARGET_DAYS = 4


def load(db_path: Path) -> pd.DataFrame:
    if not db_path.exists():
        raise FileNotFoundError(f"Database not found: {db_path}")
    with sqlite3.connect(db_path) as con:
        df = pd.read_sql("SELECT * FROM requests", con)
    return df


def clean(df: pd.DataFrame) -> pd.DataFrame:
    """Normalise types, drop exact duplicates, surface data-quality issues."""
    before = len(df)
    df = df.drop_duplicates(subset="id").copy()
    for col in ("created", "due", "closed"):
        df[col] = pd.to_datetime(df[col], errors="coerce")
    for col in ("team", "owner", "priority", "status"):
        df[col] = df[col].astype("string").str.strip()
    df["sla_met"] = df["sla_met"].map({"Yes": True, "No": False})
    issues = {
        "duplicate_ids_removed": before - len(df),
        "missing_owner": int(df["owner"].isna().sum()),
        "closed_without_date": int(
            ((df["status"] == "Closed") & df["closed"].isna()).sum()
        ),
        "due_before_created": int((df["due"] < df["created"]).sum()),
    }
    print("Data-quality check:", issues)
    return df


def summarise(df: pd.DataFrame) -> None:
    closed = df[df["status"] == "Closed"].copy()
    backlog = df[df["status"] != "Closed"].copy()
    closed["handling_days"] = (closed["closed"] - closed["created"]).dt.days
    backlog["age_days"] = (pd.Timestamp.today().normalize()
                           - backlog["created"]).dt.days

    print(f"\nRequests {len(df)} · Closed {len(closed)} · Backlog {len(backlog)}")
    print(f"SLA met: {closed['sla_met'].mean():.1%} "
          f"(target: closed within {SLA_TARGET_DAYS} days)")
    print(f"Median handling time: {closed['handling_days'].median():.1f} days")

    scorecard = (
        backlog.groupby("team")
        .agg(backlog=("id", "count"),
             critical=("priority", lambda s: (s == "Critical").sum()),
             median_age=("age_days", "median"))
        .join(closed.assign(sla=closed["sla_met"].astype(float))
              .groupby("team")["sla"].mean().rename("sla_pct"))
        .sort_values("backlog", ascending=False)
    )
    scorecard["sla_pct"] = (scorecard["sla_pct"] * 100).round(1)
    print("\nTeam scorecard:\n", scorecard.to_string())

    trend = (
        df.assign(month=df["created"].dt.to_period("M"))
        .groupby("month")
        .agg(created=("id", "count"),
             closed=("status", lambda s: (s == "Closed").sum()))
    )
    trend["created_mom_change"] = trend["created"].diff()
    print("\nMonthly trend:\n", trend.to_string())

    stale = backlog[backlog["age_days"] > 30]
    print(f"\nRisk: {len(stale)} open requests older than 30 days, "
          f"{(stale['priority'] == 'Critical').sum()} of them Critical — "
          "clear these before chasing new intake.")


def main() -> int:
    db = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(
        "03-data-intelligence-lab.db")
    try:
        summarise(clean(load(db)))
    except (FileNotFoundError, sqlite3.Error, pd.errors.DatabaseError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
