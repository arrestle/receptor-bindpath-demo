# AAP Execution Node BindPath Testing

Reproducible containerized environment to demonstrate systemd BindPath workaround for Ansible Automation Platform execution nodes with `noexec` on `/tmp`.

## Problem

Enterprise security policies often require `/tmp` to be mounted with `noexec` flag. This prevents AAP execution nodes from running jobs because:
- Ansible playbooks write temporary scripts to `/tmp`
- `noexec` prevents script execution
- Jobs fail with "Permission denied"

## Solution

Use systemd `BindPaths` to transparently redirect `/tmp` to an alternate directory with exec permissions.

```ini
# In receptor.service:
[Service]
BindPaths=/awxjobs:/tmp:rbind
```

**Result:** Application writes to `/tmp`, files actually go to `/awxjobs` (which has exec permissions).

## Demo

![BindPath Demo](bindpath-demo.gif)

The demo shows:
1. Submitting work via receptor
2. Job writes to `/tmp/bindpath-test-*.txt`
3. Files actually appear in `/awxjobs/` (BindPath working!)

## Quick Start

```bash
# Build and run complete test
make all

# Or step-by-step:
make build    # Build container image (~5 min first time)
make up       # Start execution node
make test     # Submit test job
make validate # Verify BindPath worked
make clean    # Tear down when done
```

## What This Demonstrates

**Customer Scenario:**
- Execution node with `noexec` on `/tmp` (security hardening)
- systemd BindPath configured: `/awxjobs:/tmp:rbind`
- Receptor receives work submission
- Job writes to `/tmp/test-file.txt`
- **File actually appears in `/awxjobs/test-file.txt`** ✅
- Completely transparent to Receptor and job code

## Prerequisites

- podman
- podman-compose: `pip3 install podman-compose`
- Python 3 with venv (for receptorctl)

## Architecture

```
Container: aap-execution-bindpath-test
├─ systemd (PID 1)
│  └─ receptor.service
│     ├─ BindPaths=/awxjobs:/tmp:rbind
│     └─ Receptor process
│        └─ Work units (write to /tmp → redirected to /awxjobs)
│
├─ Volumes:
│  ├─ ./receptor.conf → /etc/receptor/receptor.conf (config)
│  ├─ ../receptor/receptor → /usr/local/bin/receptor (binary)
│  └─ bindpath-data → /awxjobs (visible from host)
```

## Available Commands

```bash
make build     # Build receptor binary and container image
make up        # Start execution node container
make down      # Stop container
make test      # Submit test job via receptor
make validate  # Verify BindPath is working
make logs      # Show receptor logs
make shell     # Open shell in container
make clean     # Remove everything
make all       # Full test cycle (build → up → test → validate)
```

## Verification

After `make test`, `make validate` shows:

```
1. BindPath configuration in systemd:
   BindPaths=/awxjobs:/tmp:rbind ✅

2. Files in /awxjobs (real location):
   /awxjobs/bindpath-test-*.txt ✅

3. Job wrote to /tmp (virtual location):
   echo "test" > /tmp/bindpath-test-*.txt

Result: Files appear in /awxjobs! BindPath working! ✅
```

## Customer Use Cases

Based on real customer deployments:

| Customer | Problem | BindPath Config |
|----------|---------|-----------------|
| Government | /tmp too small (73GB used) | `/awxjobs:/tmp:rbind` |
| Healthcare | Security requires noexec on /tmp | `/var/lib/awx/awxjobs:/tmp:rbind` |
| Manufacturing | Security requires noexec on /tmp | `/opt/ansible:/tmp:rbind` |

All using hybrid deployments: Managed AAP control plane + on-prem execution nodes.

## Files

| File | Purpose |
|------|---------|
| `Dockerfile.execution-node` | UBI9 + systemd + receptor with BindPath |
| `receptor.conf` | Receptor configuration (mounted as volume) |
| `podman-compose.yml` | Container orchestration |
| `Makefile` | Test automation commands |
| `README.md` | This file |
| `TECHNICAL-ANALYSIS.md` | Detailed technical analysis and recommendations |
| `.gitignore` | Ignore patterns for build artifacts |
| `LICENSE` | MIT license |

## How BindPath Works

```
┌─────────────────────────────────────────┐
│  Receptor Process                       │
│                                          │
│  Code: write("/tmp/job.txt")           │
│         ↓                                │
│  [Kernel BindPath intercepts]           │
│         ↓                                │
│  Actually: /awxjobs/job.txt             │
│  (has exec permissions)                 │
│                                          │
│  Child processes (ansible-runner):      │
│  - Inherit redirect automatically       │
│  - No configuration needed              │
└─────────────────────────────────────────┘
```

## Customer Manual Process (What This Simulates)

**Step 1:** Customer installs AAP normally

**Step 2:** Jobs fail with permission denied

**Step 3:** Support engineer guides customer:

```bash
# Create directory with exec permissions
sudo mkdir -p /awxjobs
sudo chown awx:awx /awxjobs

# Configure BindPath
sudo systemctl edit receptor.service
# Add: BindPaths=/awxjobs:/tmp:rbind

# Restart
sudo systemctl daemon-reload
sudo systemctl restart receptor.service
```

**Step 4:** Jobs now work ✅

## Podman Learning Notes

- **Build cache is aggressive:** Use `--no-cache` when troubleshooting
- **Containers don't auto-update:** Use `--force-recreate` after rebuild
- **Volume mounts for iteration:** Edit config on host, restart container (no rebuild)
- **COPY for static files:** Binaries, dependencies (baked at build time)
- **`-d` flag:** Detached mode (background)

## Troubleshooting

**Receptor won't start:**
```bash
podman exec aap-execution-bindpath-test systemctl status receptor.service
podman exec aap-execution-bindpath-test journalctl -u receptor.service
```

**BindPath not working:**
```bash
# Check configuration
podman exec aap-execution-bindpath-test systemctl cat receptor.service

# Check mount namespace
podman exec aap-execution-bindpath-test cat /proc/self/mountinfo | grep tmp
```

**Container issues:**
```bash
podman logs aap-execution-bindpath-test
podman exec -it aap-execution-bindpath-test /bin/bash
```

## License

MIT

## References

- Related JIRA: AAP-55688, AAPRFE-2464
- Support Cases: 04261222, 04275627, 04269285, 04161777
- Customer Success Rate: 100% (4/4 cases resolved)

