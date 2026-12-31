"""Receipt worker: gives every payment a receipt number, exactly one each."""
import os
import signal
import sys
import time

import psycopg
import redis
from prometheus_client import Counter, Gauge, start_http_server

RECEIPTS = Counter("fees_receipts_total", "Receipts that were given")
BACKLOG = Gauge("fees_worker_backlog", "Payments that wait in the queue")

signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
queue = redis.Redis(host=os.environ["QUEUE_HOST"], decode_responses=True)


def connect():
    return psycopg.connect(
        host=os.environ["DB_HOST"], dbname=os.environ["DB_NAME"],
        user=os.environ["DB_USER"], password=os.environ["DB_PASSWORD"],
    )


def give_receipt(db, payment):
    # Safe to repeat: a payment that already has a receipt is not changed.
    receipt = f"RCT-{payment:06d}"
    done = db.execute(
        "UPDATE payments SET receipt = %s WHERE id = %s AND receipt IS NULL",
        (receipt, payment),
    )
    if done.rowcount:
        RECEIPTS.inc()
        print(f"payment {payment} -> {receipt}", flush=True)


def catch_up():
    # The queue is fast but can lose messages. The database is the truth.
    with connect() as db:
        missed = db.execute("SELECT id FROM payments WHERE receipt IS NULL")
        for (payment,) in missed.fetchall():
            give_receipt(db, payment)


start_http_server(9100)
print("receipt worker waiting for payments", flush=True)
while True:
    try:
        BACKLOG.set(queue.llen("receipts"))
        item = queue.brpop("receipts", timeout=5)
        if item is None:
            catch_up()
        else:
            with connect() as db:
                give_receipt(db, int(item[1]))
    except (redis.RedisError, psycopg.OperationalError) as problem:
        print(f"WARNING {problem}. Trying again.", flush=True)
        time.sleep(2)
