# MY-Lineage-test

Experimental GitHub Actions workspace for building LineageOS 20 for Motorola xpeng (Edge S30 / moto g200 5G).

## Current probe workflow

`.github/workflows/probe.yml` measures the things that decide whether a free public GitHub runner can build this tree:

- runner CPU/RAM/disk before and after cleanup;
- rclone connectivity and quota for `onedrive:` and `gpan:`;
- upload/download throughput **from the GitHub Actions runner** (not from a local machine);
- optionally, a real LineageOS 20 xpeng `repo sync` inside `ubuntu:20.04`, including disk usage and compressed source-tree size.

## Required secret

Repository secret:

- `RCLONE_CONFIG` — a complete rclone config containing the `onedrive` and `gpan` remotes.

The workflow writes this secret only to the runner-local rclone config file and never prints it.

## Manual runs

Use **Actions → Probe runner and cloud storage → Run workflow**.

Inputs:

- `remote`: `both`, `onedrive`, or `gpan`;
- `speedtest_size_mb`: size of the temporary upload/download test file;
- `sync_probe`: when true, runs the full LOS20 xpeng repo-sync measurement.

The workflow is manual-only (`workflow_dispatch`) so documentation/commit pushes do not consume runner minutes.

This is an experiment. Do not commit credentials, signing keys, or private build keys to this repository.

See [HANDOFF.md](HANDOFF.md) for the current experiment state and next steps.
