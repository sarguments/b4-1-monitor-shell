## ADDED Requirements
### Requirement: Read-only system checks
The Bash monitor SHALL check the agent_app.py process and TCP 15034 LISTEN; either missing is fatal and returns 1. An inactive or unverifiable firewall SHALL warn without turning an otherwise healthy check into a failure.

#### Scenario: Unavailable service
- **WHEN** the configured process is absent or the configured TCP port is not listening
- **THEN** the command exits 1 without adding a healthy sample.

### Requirement: Resource warnings and bounded log
The monitor SHALL calculate CPU across two counters sampled from /proc/stat, memory from MemTotal and MemAvailable, and percent used on root from df. It SHALL warn above 20% CPU, 10% memory or 80% disk, print the measurements and append the required timestamped sample to monitor.log using serialization and bounded numbered rotation. Measurement or write failure SHALL be explicit, not silently invent a healthy sample.

#### Scenario: Resource threshold exceeded
- **WHEN** the target is healthy and a resource exceeds its threshold
- **THEN** the command emits WARNING and still appends a sample.

#### Scenario: Retention limit
- **WHEN** adding a sample would exceed the log capacity
- **THEN** rotate and retain at most ten files total including active.
