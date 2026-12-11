# ARTEX-ADB-INTEGRATION
A simple tool for ADB integration into ARTEX. 
Mobile app security assessment — the core one. Pull an installed APK off the device, statically analyze it (hardcoded secrets, API keys, endpoints, third-party trackers), then watch it at runtime via logcat, process/service state, and Frida hooks. Static + dynamic on the same target is the whole point.
Privacy audits — see what data an app actually reads and which servers it talks to, versus what its policy claims.
Suspicious/unknown APK triage — inspect a sketchy app on a throwaway device before trusting it.
Version diffing — REA's compare tools show what changed between two builds of an app (new permissions, new endpoints, changed behavior).
