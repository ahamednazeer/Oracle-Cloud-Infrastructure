# Daily PostgreSQL 18 logical backup

The timer runs at 20:00 UTC with up to five minutes of jitter. Persistent scheduling catches a missed run after reboot. One encrypted object per UTC date is allowed. A failed attempt needs operator investigation. Check service status and the journal daily, then independently confirm the latest object and rehearse recovery.

## Prerequisites before the first backup

Cloud-init enables the timer. Until a protected libpq service exists the job fails before any OCI operation. Confirm the dependencies and check the first successful run before relying on this schedule.

* Use a dedicated unversioned private bucket with one writer and lifecycle expiry. Allow the instance principal OBJECT_INSPECT on this bucket and OBJECT_CREATE only under `logical/`. Exclude overwrite, download and delete. Keep instance metadata inaccessible to untrusted workloads. Verify actual tenancy headroom including state, other objects and API requests. This local cap cannot enforce tenancy-wide limits or coordinate competing hosts.
* Install Python 3, OCI CLI, age and PostgreSQL client 18. Use a non-login pgbackup system account. Root owns the units, script and mode 0600 environment file. Supply OCI_REGION, OCI_NAMESPACE, OCI_BUCKET, AGE_RECIPIENT (public X25519 recipient), MAX_DUMP_BYTES and MAX_BUCKET_BYTES there. Keep the recovery identity offline.
* Provision `/etc/pgbackup/pg_service.conf` privately outside Terraform, owned by pgbackup mode 0600. Define section `[logical_backup]` with database, restricted dump user, host, port and a protected absolute passfile path. Use verified TLS with a trusted CA for TCP or an authenticated local socket. Confirm full table, sequence, extension and policy access. Never expose PostgreSQL publicly for this job. No app or Docker dependency.
* Reserve space for the ciphertext cap plus 128 MiB on encrypted /var/tmp. The unit uses a private temporary directory. PostgreSQL streams its custom archive into age. Only ciphertext goes to staging. Checksum and size verification cannot prove restorability.

## Operations and cost

[READ-ONLY object list](https://docs.oracle.com/en-us/iaas/tools/oci-cli/latest/oci_cli_docs/cmdref/os/object/list.html) counts every current object before dumping and again before upload, then verifies the new key and size. [WRITE / MODIFY object put](https://docs.oracle.com/en-us/iaas/tools/oci-cli/latest/oci_cli_docs/cmdref/os/object/put.html) creates one unique single-part object without overwrite, with checksum verification. Listings, existence checks, instance authentication, retries and storage consume allowances. If a limit is hit, the job stops without pruning or changing retention. Check lifecycle lag before retrying. Never widen access to bypass a failure.

Use a separate recovery identity to fetch a selected object into isolated storage. Decrypt with age on the recovery host, inspect with pg_restore 18 --list, then follow the TimescaleDB restoration sequence in [Timescale logical backup guidance](https://www.tigerdata.com/docs/deploy/self-hosted/backup-and-restore/logical-backup). Recover roles and grants separately. Verify hypertables, row counts, timestamps, credentials and disabled automation before application access. A database dump excludes external model files, role definitions and Terraform state.

Run `python3 -B test_logical.py` here for mocked checks. Verify the units with systemd-analyze and test the full workflow only on an approved isolated target. A mocked upload does not test IAM, CLI behavior, dump permissions, timing or restore.
