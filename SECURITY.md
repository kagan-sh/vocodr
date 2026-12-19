# Security

Report a vulnerability privately through GitHub: the repository's **Security** tab, then **Report a
vulnerability**. Please do not open a public issue for it.

Say what an attacker can do, the steps to reproduce it, and the Vocodr and macOS versions.

Vocodr runs on your Mac with the Microphone and Accessibility permissions, listens on a Unix socket
that only your user can open, and downloads models from pinned Hugging Face commits checked by
sha256. A report about any of these is welcome.
