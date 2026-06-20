"""
Tiny Flask app used to DEMONSTRATE security scanning.
It contains 3 DELIBERATE flaws so the scanners have something to find.
Search for "DEMO-FLAW" to see them. Fix them to watch the pipeline go green.
"""
import os
import sqlite3
from flask import Flask, request, jsonify

app = Flask(__name__)

# DEMO-FLAW #1 (secret scanning -> gitleaks):
# A hardcoded credential. Real secrets must come from env vars / a secrets manager.
AWS_SECRET_ACCESS_KEY = "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"  # noqa


@app.route("/health")
def health():
    return jsonify(status="ok")


@app.route("/user")
def get_user():
    # DEMO-FLAW #2 (SAST -> bandit/semgrep): SQL injection via string formatting.
    user_id = request.args.get("id", "1")
    conn = sqlite3.connect(":memory:")
    cur = conn.cursor()
    query = "SELECT * FROM users WHERE id = '%s'" % user_id  # FIX-ME
    cur.execute(query)
    return jsonify(query=query)


@app.route("/calc")
def calc():
    # DEMO-FLAW #3 (SAST -> bandit): eval() on user input = remote code execution.
    expr = request.args.get("expr", "1+1")
    return jsonify(result=eval(expr))  # FIX-ME


if __name__ == "__main__":
    # 0.0.0.0 + debug=True is itself a finding bandit will flag.
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8080")))
