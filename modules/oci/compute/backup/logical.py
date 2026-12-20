"""Scheduled PostgreSQL dump. Requires a dedicated single-writer bucket."""
import datetime as dt
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess as sp
import tempfile
import uuid


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def inventory(rows):
    require(isinstance(rows, list), "invalid listing")
    sizes = {}
    for row in rows:
        name, size = row["name"], row["size"]
        require(isinstance(name, str) and name and name not in sizes, "bad key")
        require(type(size) is int and size >= 0, "bad size")
        sizes[name] = size
    return sizes


def bounded_copy(src, dest, limit):
    total = 0
    while True:
        block = src.read(min(1024 * 1024, limit - total + 1))
        if not block:
            break
        total += len(block)
        require(total <= limit, "ciphertext exceeds allowance")
        dest.write(block)
    require(total > 0, "empty ciphertext")


def dump(path, recipient, limit):
    pg_dump_bin = os.environ.get("PG_DUMP_BIN") or shutil.which("pg_dump") or "/usr/bin/pg_dump"
    args = [
        pg_dump_bin,
        "--format=custom",
        "--no-password",
        "--lock-wait-timeout=60s",
        "--dbname=service=logical_backup",
    ]
    with sp.Popen(args, stdout=sp.PIPE, stderr=sp.DEVNULL) as pg:
        try:
            with sp.Popen(
                ["age", "-r", recipient],
                stdin=pg.stdout,
                stdout=sp.PIPE,
                stderr=sp.DEVNULL,
            ) as enc:
                pg.stdout.close()
                try:
                    with path.open("xb") as stream:
                        bounded_copy(enc.stdout, stream, limit)
                    require(enc.wait() == 0, "age failed")
                finally:
                    if enc.poll() is None:
                        enc.kill()
            require(pg.wait() == 0, "pg_dump failed")
        finally:
            if pg.poll() is None:
                pg.kill()


def oci(action, *args):
    env = os.environ
    return sp.check_output(
        [
            "oci",
            "os",
            "object",
            action,
            "--auth",
            "instance_principal",
            "--namespace",
            env["OCI_NAMESPACE"],
            "--bucket-name",
            env["OCI_BUCKET"],
            "--region",
            env["OCI_REGION"],
            "--output",
            "json",
            *args,
        ],
        stderr=sp.DEVNULL,
        stdin=sp.DEVNULL,
        timeout=1800,
    )


def listing():
    result = json.loads(oci("list", "--all", "--fields", "name,size"))
    require(not result.get("next-start-with"), "partial listing")
    return inventory(result["data"])


def backup(folder, recipient, cap, budget):
    require(0 < cap <= budget and cap <= 5_000_000_000, "invalid limits")
    require(re.fullmatch(r"age1[a-z0-9]{58}", recipient), "invalid recipient")
    day = dt.datetime.now(dt.timezone.utc).strftime("logical/%Y-%m-%d/")
    key = day + uuid.uuid4().hex + ".dump.age"
    before = listing()
    require(not any(k.startswith(day) for k in before), "already backed up today")
    limit = min(cap, budget - sum(before.values()))
    require(limit > 0, "bucket full")
    require(shutil.disk_usage(folder).free >= limit + 128 * 1024**2, "low staging space")
    with tempfile.TemporaryDirectory(dir=folder) as temp:
        path = Path(temp) / "encrypted"
        dump(path, recipient, limit)
        size = path.stat().st_size
        require(0 < size <= limit, "invalid encrypted size")
        current = listing()
        require(not any(k.startswith(day) for k in current), "concurrent backup")
        require(sum(current.values()) + size <= budget, "insufficient allowance")
        oci(
            "put",
            "--file",
            str(path),
            "--name",
            key,
            "--no-multipart",
            "--no-overwrite",
            "--verify-checksum",
        )
        require(listing().get(key) == size, "upload verification failed")
        print("Verified uploaded bytes", size, key)


if __name__ == "__main__":
    import fcntl

    os.umask(0o077)
    env = os.environ
    service = Path("/etc/pgbackup/pg_service.conf")
    info = service.lstat()
    require(
        stat.S_ISREG(info.st_mode)
        and info.st_uid == os.getuid()
        and stat.S_IMODE(info.st_mode) == 0o600,
        "unsafe service configuration",
    )
    env["PGSERVICEFILE"] = str(service)
    folder = Path("/run/logical-backup")
    with (folder / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        backup(
            "/var/tmp",
            env["AGE_RECIPIENT"],
            int(env["MAX_DUMP_BYTES"]),
            int(env["MAX_BUCKET_BYTES"]),
        )
