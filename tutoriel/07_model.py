# STEP 7. Predict unhappy customers. Paste each block in a notebook cell.
import os
from datetime import datetime
import pandas as pd
import psycopg
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import classification_report, confusion_matrix
from sklearn.tree import DecisionTreeClassifier, export_text

# 1. Training table: one row per delivered order with a score
db = psycopg.connect(host="localhost", port=os.getenv("PGPORT", "5432"), user="postgres",
                     dbname=os.getenv("PGDATABASE", "olist"), password=os.getenv("PGPASSWORD"))
cur = db.execute("""
    SELECT o.order_id, d.day, o.score, o.delivery_days, o.late_days, o.items, o.sellers,
           o.price::float AS price, o.freight::float AS freight
    FROM dw.v_order o JOIN dw.dim_date d ON d.date_key = o.purchase_date_key
    WHERE o.late_days IS NOT NULL AND o.score IS NOT NULL ORDER BY d.day, o.order_id""")
df = pd.DataFrame(cur.fetchall(), columns=[c.name for c in cur.description])
df["unhappy"] = (df["score"] <= 2).astype(int)
print("Unhappy customers:", round(100 * df["unhappy"].mean(), 1), "%")

# 2. Split by date: the past to learn, the future to test
X = ["delivery_days", "late_days", "items", "sellers", "price", "freight"]
cut = df["day"].iloc[int(len(df) * 0.8)]
train, test = df[df["day"] < cut], df[df["day"] >= cut]

# 3. Two models. "balanced" because unhappy customers are rare
tree = DecisionTreeClassifier(max_depth=5, class_weight="balanced", random_state=0)
forest = RandomForestClassifier(100, min_samples_leaf=20, class_weight="balanced", random_state=0, n_jobs=-1)
for name, model in [("TREE", tree), ("FOREST", forest)]:
    model.fit(train[X], train["unhappy"])
    predicted = model.predict(test[X])
    print(name, confusion_matrix(test["unhappy"], predicted), sep="\n")
    print(classification_report(test["unhappy"], predicted))

# 4. Explain: which columns matter, and the first rules
print(pd.Series(forest.feature_importances_, X).sort_values(ascending=False).round(2))
print(export_text(tree, feature_names=X, max_depth=2))

# 5. Write the scores back to the warehouse
proba = forest.predict_proba(test[X])[:, 1]
rows = [(o, round(float(p), 4), int(p >= 0.5), datetime.now()) for o, p in zip(test["order_id"], proba)]
db.execute("TRUNCATE dw.score_mecontentement")
with db.cursor() as c:
    c.executemany("INSERT INTO dw.score_mecontentement VALUES (%s, %s, %s, %s)", rows)
db.commit()
print(len(rows), "scores written")
