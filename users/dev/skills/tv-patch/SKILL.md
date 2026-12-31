---
name: tv-patch
description: >-
  Check, repair or change the ad-removal patch on Ethan's TV (TCL 55QM7L, Google
  TV) over ADB. Compares the TV with the declared config (tv-patch.conf),
  re-disables TCL packages that came back, and reviews new ones. Use for the
  roughly monthly TV check, after a TV firmware update, when ads reappear, or when
  a TV app misbehaves and the patch may be the cause.
---

# TV patch

`tv-patch.conf` declares the patch, `tv-patch` applies it, and
`known-packages.txt` lists packages already reviewed. Edit them in
`my-system/users/dev/skills/tv-patch/`, never in the deployed copy, and run the
script from there too.

TCL's updater (`com.tcl.ttvs`) can re-enable packages without a firmware
update, so check for drift and not just for a new version.

## Check and repair

1. Debugging is normally left on. If the TV does not answer, Ethan turns on
   Settings > System > Developer options > USB debugging (and Wireless debugging
   if needed) and accepts the prompt on the TV.
2. Connect and check: `TV_ADDR=<ip>:5555 ./tv-patch check`. This changes nothing.
3. `DRIFT` on a declared item: `./tv-patch apply <item>`, one at a time. Each
   apply runs a health check.
4. `NEW` package: find out what it is and ask Ethan before disabling it. Add it
   to `tv-patch.conf` with a reason, apply it, then run `./tv-patch accept`.
5. After changes, wait 90 seconds, `adb reboot`, then run `check` and `health`.

Debugging stays on by Ethan's choice: the TV only accepts computers approved on
its screen. An "Allow debugging?" prompt nobody expected should be declined.

## When something breaks

- An app will not load or sign in: `./tv-patch restore private_dns_mode` first.
- Otherwise restore the most recent item, or everything: `./tv-patch restore all`.
- Never disable the packages listed at the end of `tv-patch.conf`.

## Boundaries

- Disable, never uninstall. No root, no flashing. TCL's USB update factory
  resets the TV.
- Keep the ADB key, the TV's address and device identifiers out of the repo.

Research and the original state: `/srv/dev/projects/tv/`.
