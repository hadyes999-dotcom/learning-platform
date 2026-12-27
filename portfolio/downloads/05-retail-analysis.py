"""Retail Revenue & Margin — independent fictional dataset (2,400 orders).
Run: python3 05-retail-analysis.py  (reads 05-retail-orders.csv beside it)
Finding: Q4 revenue is highest but gross margin falls 22.9% -> 17.5%,
driven by Electronics discounting (5.5% category margin)."""
import csv, pathlib, collections
rows=list(csv.DictReader(open(pathlib.Path(__file__).with_name("05-retail-orders.csv"))))
for r in rows:
    for k in ("month","quantity","returned"): r[k]=int(r[k])
    for k in ("revenue_usd","cost_usd"): r[k]=float(r[k])
def margin(s):
    rev=sum(r["revenue_usd"] for r in s); return rev, 100*(rev-sum(r["cost_usd"] for r in s))/rev
rev,m=margin(rows); print(f"orders={len(rows)} revenue=${rev:,.0f} gross_margin={m:.1f}% AOV=${rev/len(rows):.0f}")
for q in range(4):
    s=[r for r in rows if (r["month"]-1)//3==q]; rv,mm=margin(s); print(f"Q{q+1}: orders={len(s)} revenue=${rv:,.0f} margin={mm:.1f}%")
for cat in sorted({r["category"] for r in rows}):
    s=[r for r in rows if r["category"]==cat]; rv,mm=margin(s)
    print(f"{cat}: revenue=${rv:,.0f} margin={mm:.1f}% returns={100*sum(r['returned'] for r in s)/len(s):.1f}%")
