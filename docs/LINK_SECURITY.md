# Second-phone link: security model

- Pairing: the host shows a 6-digit code (expires after 10 minutes; five wrong attempts lock new joins for a minute).
- The client sends only its ephemeral public key in HELLO. The pairing code never travels. It is only an input to the AUTH HMAC, which proves both sides hold the session key and the code.
- Every frame after the handshake is AES-128-GCM. The nonce is a direction byte (host to client = 1, client to host = 2) plus a per-direction counter, so a key and nonce pair is never reused across directions.
- A wrong code ends as a closed connection after AUTH; the host counts it toward the lockout.
- Known limit: an ACTIVE man in the middle on the same LAN who relays the handshake can still brute-force the 6-digit code offline from the AUTH proof. A PAKE would close this later. Passive sniffing is safe.
- "Terminal only" access means the guest sees a terminal view only. The shell can still reach all project files.
