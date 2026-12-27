"""End-to-End Analytics Pipeline — Q3 SLA root-cause investigation.
Run: python 03-python-analysis.py   (expects 03-analytics-pipeline.db beside it)
Findings on the demonstration dataset: SLA 95.8% (Q2) -> 81.3% (Q3), -14.5 pts.
"""
import sqlite3, pandas as pd, numpy as np
import matplotlib; matplotlib.use("Agg"); import matplotlib.pyplot as plt

con = sqlite3.connect("03-analytics-pipeline.db")
raw = pd.read_sql("SELECT * FROM raw_requests", con)
print(f"Raw rows: {len(raw):,} | duplicates: {raw.duplicated('request_id').sum()} | missing region: {raw.region.isna().sum()}")

df = pd.read_sql("SELECT * FROM clean_requests", con, parse_dates=["created_at","closed_at"])
print(f"Clean rows: {len(df):,}")

# Outlier detection on resolution time (IQR)
closed = df[df.status=="Closed"].copy()
q1,q3 = closed.resolution_h.quantile([.25,.75]); iqr=q3-q1
out = closed[closed.resolution_h > q3+1.5*iqr]
print(f"Resolution outliers (>Q3+1.5IQR): {len(out)} ({100*len(out)/len(closed):.1f}%)")

# Quarterly SLA + segmentation
closed["sla_pct"] = closed.sla_met*100
print(closed.groupby("quarter").sla_pct.mean().round(1))
print("\nQ3 worst department x category:")
print(closed[closed.quarter==3].groupby(["department","category"]).sla_pct.agg(["mean","count"])
      .query("count>=15").sort_values("mean").head(8).round(1))

# Executive chart export
m = closed.groupby("month").sla_pct.mean()
fig,ax = plt.subplots(figsize=(10,4.5))
ax.plot(m.index,m.values,marker="o",color="#0E7C7B",lw=2.5); ax.axvspan(6.5,9.5,color="#D97706",alpha=.15)
ax.set(title="SLA % by month — Q3 vendor bottleneck",xlabel="Month",ylabel="SLA %"); ax.grid(axis="y",alpha=.3)
fig.tight_layout(); fig.savefig("sla_trend.png",dpi=200)
print("Saved sla_trend.png")
