# temp_tests — how to run the tests

One-off CC:Tweaked programs. Delete this folder when the results are in.

---

## Your setup

```
[chest] --- computer --- [wired modem] ~~~ cable ~~~ [wired modem] --- [cannon mount]
```

- The chest is attached **directly** to the computer (a peripheral can only be
  wired to the computer, not to another peripheral).
- The cannon mount is reached over the **wired modem** network.
- Ammo gets into the autocannon breech through a **hopper from below**.
- The radar bearings are also on the wired network.

`peripheral.getNames()`, `peripheral.find()` and `peripheral.wrap()` all see
remote peripherals transparently. The modem must be **attached** (right click
it once), otherwise it shows up as a side but exposes no remote names.

---

## What is settled, and where the proof lives

Everything below is confirmed by bytecode or by a measured shot. Do not re-test
it; the proof is named so it can be re-read instead.

### Aiming the cannon

`setYaw` and `setPitch` write the angle field directly, no kinetic power:

```java
public void setYaw(float yaw)     { this.cannonYaw = yaw; }
public void setPitch(float pitch) { this.cannonPitch = pitch; }
```

The cannon must be **assembled**, otherwise `tick()` wipes the angles every
tick (`if (!this.running) { cannonYaw = facing.toYRot(); cannonPitch = 0; }`).

A positive `cannonPitch` raises the barrel whichever way the mount faces:
`updateContraptionAngles` multiplies by an orientation sign and
`PitchOrientedContraptionEntity` then applies `setXRot(-pitch)`, so the two
cancel. Confirmed in game: `setPitch(+10)` on a south-facing mount sent the
barrel up.

### Shell physics

From `data/createbigcannons/munition_properties/projectiles/flak_autocannon.json`
and `data/minecraft/dimension_munition_properties/overworld.json`:

```
gravity -0.025    drag 0.01 linear    quadratic_drag false
gravity_multiplier 1    drag_multiplier 1
```

`AbstractCannonProjectile.getForces()` turns that into
`F = -drag*v + (0, gravity, 0)`, and `tick()` integrates it Verlet style:

```
pos = pos + v + 0.5*F(v)
v   = v + F(v)
```

One drag coefficient on all three components means the heading never bends,
so a shot splits into a yaw and a vertical plane.

**The shell does not fly flat.** Firing level it drops about 20 blocks over
260, which is why early lead shots went low.

### Muzzle speed

`v0 = 7.520 blocks/tick`, back-solved from three `t14` shots and confirmed
again from a radar sample in `t16` (7.5116). Recalibrate with `t14` only if the
ammo type changes.

### Radar tracks

```
{ position={x,y,z}, velocity={x,y,z}, category, id, scannedTime, entityType }
```

Categories: PLAYER, MOB, HOSTILE, ANIMAL, SABLE, PROJECTILE, CONTRAPTION,
ITEM, MISC. The radar rescans every 5 ticks (`getGameTime() % 5 != 1`).

Two traps that cost real time:

- **A fresh `id` on every rescan.** One moving target comes back as a chain of
  ids, each with a single sample. Never group samples by id.
- **An activated radar becomes a hitboxed entity** and reports itself as a
  track, category CONTRAPTION. Filter it by its own position, never by entity
  type alone: a target built from Create blocks is reported as
  `entity.create.stationary_contraction`, the same name as the radar platform.

`os.clock()` in CC counts ticks (`clock * 0.05`), and `scannedTime` is the same
game clock, so the age of a track can be measured instead of guessed.

### What cannot be read from the API

- `fire()` returns `ok=true` even with an empty breech. It does not mean a shot
  happened.
- The loaded shell is invisible to CC. Firing is fire-and-forget.
- `pushItems` into the mount is impossible: `CannonMountPeripheral` does not
  override `getTarget()`, so the generic inventory methods get `null`. Ammo
  goes in by hopper.

So a shot is scored by comparing the aim point with where the target actually
was when the shell should have arrived, not by watching for a hit.

---

## Program list

| # | Program | Fires? | Purpose |
|---|---|---|---|
| 1 | `t10_radar` | no | read the track table, check the mount can be aimed |
| 2 | `t12_calibrate45` | yes | old 45 degree calibration, superseded by t14 |
| 3 | `t13_salvo` | yes | fire a salvo, check which radars see the shell |
| 4 | `t14_horizontal` | yes | flat shots, measure `v0` and `drag` |
| 5 | `t15_lead` | yes | one shot at a chosen track, with lead |
| 6 | `t16_trajectory` | yes | record the shell in flight, measure the launch state |
| 7 | `t17_track` | yes | live tracking, first attempt |
| 8 | `t18_track` | yes | live tracking, second attempt |
| 9 | `t19_track` | yes | measured speed |
| 10 | `t20_track` | yes | aim at the body, first runnable version |
| 11 | `t24_firerate` | yes | firing rate against the limiter |
| 12 | `t25_track` … `t30_track` | yes | lead scale, scan age, turn detection |
| 13 | `t31_track` … `t34_track` | yes | lead scale confirmation, body centre, flight cap |
| 14 | **`t35_track`** | **yes** | **the current one: flight cap 7, no debug solves** |

All programs append to `test_results.txt`. Send that file back whole.

### Run results

Every number below is recomputed from the logs (`t31_log.txt` …
`t35_log.txt` next to this folder). "Scored" means a scan of the target was
found at the moment the shell arrived, so the miss could be measured.

| run | shots | scored | hits ≤0.6 | % | median miss | moving (v≥0.10) | standing (v<0.10) |
|---|---|---|---|---|---|---|---|
| T31 | 228 | 215 | 25 | 11.6% | 2.82 | 13/187 = 7% | 12/28 = 43% |
| T32 | 239 | 231 | 20 | 8.7% | 1.83 | 2/206 = 1% | 18/25 = 72% |
| T33 | 271 | 268 | 14 | 5.2% | 3.46 | 12/247 = 5% | 2/21 = 10% |
| T34 | 286 | 285 | 32 | 11.2% | 2.34 | 14/249 = 6% | 18/36 = 50% |
| **T35** | **215** | **213** | **37** | **17.4%** | **1.70** | **13/183 = 7%** | **24/30 = 80%** |

Read the moving column, not the total: against a target that walks the result
is 7% and does not move between runs, because it is set by how far the target
travels in the 11 ticks the program cannot see. The total follows how much the
target stood still, which is the player's choice and not the program's.

The full analysis, the constants and everything that was tried and rejected
is in [`docs/AUTOCANNON.md`](../docs/AUTOCANNON.md).

### The track position is the feet, not the body

`RadarTrack` takes the position straight from the entity:

```java
public RadarTrack(Entity e)             { position = e.position(); }
public void updateRadarTrack(Entity e)  { position = e.position(); }
```

`Entity.position().y` is the **bottom** of the hitbox. For a standing player it
is the top surface of the block under his feet. The t19 log shows it plainly:
every scored position reads `y = 173.00` while the mount is at `y = 173`, so
the track sits on the floor.

Aiming at the floor is why shells went into the legs or into the ground in
front of them. A player's body is 1.8 blocks tall, so its centre is 0.9 above
the reported point. Everything else - the lead, the ballistics, the scan age,
the measured speed - was already correct.

The API does not report the hitbox height, so `t20` carries a small table by
entity type with a 0.9 default. The score is also compared against the body
centre, otherwise every shot would report a constant 0.9 of error that is not
an error.

### The velocity in a radar track is not the speed of the target

`RadarTrack` copies it straight from the entity:

```java
public RadarTrack(Entity e)             { velocity = e.getDeltaMovement(); }
public void updateRadarTrack(Entity e)  { velocity = e.getDeltaMovement(); }
```

`getDeltaMovement()` is the physics velocity, not the distance travelled. The
t18 log shows what that costs:

- **Standing still**, the aim point is `172.83` while the target is at
  `173.00`. The gap is `0.078 * (flight + age + lag)`, the fake downward speed
  times the lead time. Every shot is aimed **below** the target by exactly
  that much.
- **Walking**, the track reports `0.08` blocks/tick while the scored positions
  move `0.21` - normal walking speed. The lead is a quarter of what it should
  be, which reads in game as "no lead at all".

`t19` and `t20` therefore measure the speed from two consecutive scans of the
same track, using `position` and `scannedTime`, both of which the radar
reports:

```
v = (pos2 - pos1) / (scannedTime2 - scannedTime1)
```

Only fresh scans are fed in, and only over an interval of 1 to 8 ticks. A
radar that has lost the target keeps repeating its last scan, and dividing a
real distance by that made-up time quietly halves the speed.

### `t35_track` - the one to run

Pick a target, then move around. The gun needs two scans before it fires, so
it waits about a quarter of a second after the target starts moving.

The log line per shot carries the aim point, the measured speed and the lag:

```
T35 shot 12 range=33.2 age=4.0 lag=3.00 v=0.35 cd=6.0 yaw=62.54 pitch=-2.16 \
    t=4.6 collapse=none vmeas=(-0.051,0.000,0.350) vapi=(-0.007,-0.078,0.002) \
    aim=(4.74,173.90,54.25)
```

`aim.y` should sit about 0.9 above the floor the target stands on. If shots
still land low while `lead_err` is small, that height is wrong for this
target's entity type and belongs in the `AIM_UP` table.

Look for in the log:

- `lead_err` mostly under half a block → the aim is right
- `vmeas` matching the target's real speed → the measurement works
- `collapse=still` / `collapse=fast` → the lead was dropped on that shot
  because the two scans cancelled out; see `docs/AUTOCANNON.md` 3.2
- `t=`, the flight time: anything above `MAX_FLIGHT` is not fired at all
- `Held fire:` at the end → why the gun was silent, split by reason

`MAX_FLIGHT` is 7 ticks, which is about 55 blocks on a flat shot. Raising it
to 12 fires further but the extra shots land 4-6% of the time, so it buys
ammo spent rather than hits. The table of what each threshold costs is in the
comment above `MAX_FLIGHT` in the program and in `docs/AUTOCANNON.md` 6.7.

### `t20_track` - the earlier runnable version

Kept for comparison. It aims at the body centre and measures the speed from
two scans, but has no flight cap and no collapse handling.

### `t18_track` — the second attempt

Kept for comparison. Fixes from the t17 log: the target list is no longer
filtered silently, firing at stale tracks is stopped, the search window scales
with speed, and the barrel re-aims on every pass instead of once per scan. It
still trusts the API velocity, which is why `t19` exists.

---

## Notes

- `t10` is read-only; everything from `t12` on fires.
- All output is plain ASCII, because the CC font has no Cyrillic glyphs.
- Every call is wrapped in `pcall`, so a missing method never crashes a run.
- A full `getTracks()` over 8 radars costs about 0.45 s, longer than a short
  flight. Poll one radar per pass, not all of them.
- Result lines look like this:

```
[2026-11-25 05:30:18] T16 aim yaw=-0.917 pitch=1.716
[2026-11-25 05:31:36] T16 heading yaw_error=0.005 pitch_error=0.027
[2026-11-25 05:41:30] T17 score 12 lead_err=0.41 range=96.0
```
