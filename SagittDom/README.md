# Sagitt.Dom

The Dom's app in the Sagittarix ecosystem. It pairs with one sub's
sagitt.puppy or sagitt.kitty over the home network, shows what the sub is
doing and lets the Dom take control. Android and Windows. The plan, the
connection design and the safety rules are in `../PLAN.md`, section D.

## State

Stages D1–D3 are in. The Dom finds the sub's sagitt.puppy or sagitt.kitty
on the Wi-Fi (or types the address), pairs with the code the sub reads out
after "Give my Dom control", and from then on:

- sees the sub's real status, read every 5 seconds while the app is in front;
- picks from the sub's own task library and punishments / rewards;
- orders: current task, queue, time added or taken off, timer hidden or
  shown, answer to the sub's begging for early release, punishments,
  rewards and suggestions. Orders go through the outbox: out at once, or
  kept (also across restarts) until the sub can be reached;
- drives the sub's toy live, by hand or with a pattern, never above the
  sub's own limit;
- locks the sub up with their own settings (length, mode, hidden end,
  penalty for skipped tasks);
- sets standing rules the sub's app enforces on its own (skipped or expired
  task, a counter going up, a missed daily goal → time and / or a
  punishment), the daily quota and the Hard / Extreme profile;
- demands a photo ("Show me") and sees every picture proof in History;
- is told what the sub just did (done, skipped, begging, answers, leaks);
- is alerted at once, with a red banner on Overview, when the sub uses their
  safeword, emergency release or panic, or misses a check-in.

The sub's app runs every order with its own logic, logs it and tells the
sub. A Dom adds at most 12 h a day and 7 days per order; the sub's
safeword, emergency release and panic always win. The pairing lives in the
shared database (component `dom`). If the sub takes control back, the Dom is
out at once and sees the demo again; without a paired sub the app runs on
demo data (`lib/data/demo_sub.dart`).

## Away from home

The link only needs the sub's hub to be reachable by address, not the same
Wi-Fi. With a private VPN on both devices (Tailscale, or your own
WireGuard) the Dom keeps control from anywhere:

1. Install Tailscale on the sub's device and on the Dom's, signed in to the
   same tailnet.
2. On the sub's side open "Give my Dom control". The addresses listed there
   include the VPN one (Tailscale: `100.x.y.z`).
3. In Sagitt.Dom → Connection, type that address and the code. The port is
   added on its own (47123 for sagitt.puppy, 47133 for sagitt.kitty).

Discovery does not cross the VPN, so the address has to be typed once; after
that the pairing is remembered. Everything stays end-to-end encrypted with
the pairing key on top of the VPN. On Windows the first hub start asks the
firewall for access: allow it for private networks, and if the Tailscale
adapter is marked public, for that one too. On Android the sub's hub runs in
the background only while their Dom has access (the background-connection
notification).

## Sections

- **Overview:** level, XP, streak, today's progress, the current order, the
  lock or denial session with its real end, what the sub is doing right now,
  the queue.
- **Lock & keys:** remote keyholder. Add or take time with a reason, hide the
  timer from the sub, grant or refuse early release.
- **Orders:** the sub's own task library, order one now or queue them;
  "Show me" as a photo or a video (up to a minute); "Watch this", a video
  from the sub's own Library; "Send them under", a trance session (5–30
  min) on the sub's app, with the mantra they must type back and how well
  they did. A trance can also be a ritual step.
- **Discipline:** punishments and rewards from the sub's lists.
- **Toy:** live control of the sub's connected toy, never above their limit.
- **Suggestions:** new tasks, punishments and rewards the sub must accept;
  once accepted they start at once, go to the library only or to the queue.
- **Rituals & plans:** orders planned for a time (once or every day), kept
  and run by the sub's app even when the Dom is not there; rituals (several
  orders under one name, two to start from); check-ins during a session.
  The sub sees every plan; their safeword or emergency release calls them
  all off.
- **History:** everything the sub did and everything the Dom did.
- **Connection:** pairing, reachability and commands waiting to be sent.

## Art

`tool/generate_ui_art.py` renders `assets/art/` through the local ComfyUI,
following the "!Cloude" workflow. People are clearly adult and faceless;
most pictures show objects only.

## Build

```
flutter run -d windows
flutter build apk --release
```
