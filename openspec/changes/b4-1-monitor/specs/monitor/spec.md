## ADDED Requirements
### Requirement: Read-only system checks
The Bash monitor SHALL check the agent_app.py process and TCP 15034 LISTEN; either missing is fatal and returns 1. An inactive or unverifiable firewall SHALL warn without turning an otherwise healthy check into a failure.

#### Scenario: Unavailable service
- **WHEN** the configured process is absent or the configured TCP port is not listening
- **THEN** the command exits 1 without adding a healthy sample.

### Requirement: Resource warnings and bounded log
The monitor SHALL calculate CPU across two counters sampled from /proc/stat, memory from MemTotal and MemAvailable, and percent used on root from df. It SHALL warn above 20% CPU, 10% memory or 80% disk, print the measurements and append the required timestamped sample to monitor.log under a shared lock. Rotation SHALL be done by logrotate, run every minute by the agent-admin cron under the same lock. Measurement or write failure SHALL be explicit, not silently invent a healthy sample.

#### Scenario: Resource threshold exceeded
- **WHEN** the target is healthy and a resource exceeds its threshold
- **THEN** the command emits WARNING and still appends a sample.

#### Scenario: Retention limit
- **WHEN** monitor.log reaches 10 MiB at the next logrotate run
- **THEN** rotate it to monitor.log.1 and retain at most ten files total including active.

### Requirement: Lab firewall verification
The Bash setup SHALL require an active UFW with deny incoming, allow outgoing and deny routed defaults. In the English verbose rule table, each required TCP port (20022 and 15034) SHALL have exactly one unrestricted ALLOW IN from Anywhere for IPv4 and, when shown, IPv6. The setup SHALL NOT remove existing rules.

#### Scenario: Unexpected or incomplete rules
- **WHEN** an additional inbound opening, conflicting denial, missing family member or unrecognized rule prevents verification
- **THEN** setup exits unsuccessfully without reporting readiness. An OUT or FWD rule cannot satisfy an inbound requirement.

#### Scenario: Verified inbound rules
- **WHEN** the active policy and both inbound ports match for every displayed family without conflicts
- **THEN** setup may continue; the standalone monitor still treats unavailable or inactive firewall status as a warning.

### Requirement: Repeatable log preparation
The documented Bash procedure SHALL create missing monitor.log and .monitor.lock files only, and preserve the content and file identity of existing logs, numbered rotations 1 through 9 and the lock.

#### Scenario: Existing files or unexpected file types
- **WHEN** the procedure is repeated in an existing log directory
- **THEN** managed regular files keep their contents and identity with group agent-core and mode 0660, and symbolic links or special files cause the procedure to stop without following them.
