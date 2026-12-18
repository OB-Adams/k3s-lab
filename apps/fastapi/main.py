
import os
from pathlib import Path

import psycopg
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field


app = FastAPI(title="K3s Lab API", version="1.0.0")

SECRET_DIR = Path("/run/secrets/postgresql")


def connect_db():
    return psycopg.connect(
        host=os.environ["DB_HOST"],
        port=int(os.environ.get("DB_PORT", "5432")),
        dbname=os.environ["DB_NAME"],
        user=(SECRET_DIR / "username").read_text().strip(),
        password=(SECRET_DIR / "password").read_text().strip(),
        connect_timeout=3,
    )


class Record(BaseModel):
    message: str = Field(min_length=1, max_length=256)


@app.get("/")
def root():
    return {
        "application": "k3s-lab-api",
        "version": "1.0.0",
        "pod": os.environ.get("POD_NAME", "local"),
        "node": os.environ.get("NODE_NAME", "local"),
    }


@app.get("/healthz")
def health():
    return {"status": "healthy"}


@app.get("/readyz")
def readiness():
    try:
        with connect_db() as conn:
            conn.execute("SELECT 1")
        return {"status": "ready", "database": "connected"}
    except (psycopg.Error, OSError, KeyError, ValueError):
        raise HTTPException(
            status_code=503,
            detail="Database unavailable",
        )


@app.post("/records", status_code=201)
def create_record(record: Record):
    try:
        with connect_db() as conn:
            row = conn.execute(
                """
                INSERT INTO app.records (message)
                VALUES (%s)
                RETURNING id, message
                """,
                (record.message,),
            ).fetchone()

        return {"id": row[0], "message": row[1]}

    except psycopg.Error:
        raise HTTPException(
            status_code=503,
            detail="Database operation failed",
        )


@app.get("/records")
def get_records():
    try:
        with connect_db() as conn:
            rows = conn.execute(
                """
                SELECT id, message
                FROM app.records
                ORDER BY id DESC
                LIMIT 100
                """
            ).fetchall()

        return [
            {"id": row[0], "message": row[1]}
            for row in rows
        ]

    except psycopg.Error:
        raise HTTPException(
            status_code=503,
            detail="Database operation failed",
        )

