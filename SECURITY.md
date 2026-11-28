# Security

SLOWTOP is a read-only monitor.

- It does not modify system state, install services or load kernel drivers.
- It runs `nvidia-smi` if present and reads performance counters through PDH.
- It writes only to `%LOCALAPPDATA%\slowtop` (compiled cache, temperature probe cache, optional `-Log`).
- It does not send any data over the network.

If you find a security issue, please open a private security advisory on GitHub rather than a public issue.
