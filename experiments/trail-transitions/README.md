# Trail video transitions (parked 2026-12-31)

A test, not part of the approved templates. Adam liked Antigravity's Short
"Have you ever seen a transition like this?" (youtube.com/shorts/ixlsKEuKBlc,
by IG/timelapseworlds): the camera never stops rotating and every cut is
hidden in the spin. He chose to pass on adding it for now and come back later.

`fx.py` renders a 17 s vertical test from the Chimney Rock 360 clip:

    /opt/kinocut-venv/bin/python fx.py chimneyrock01.mp4 raw.mp4

- **Globe dive**: tiny planet (stereographic, pitch -90, fov 250) held 1.8 s,
  then pitch, fov and projection ease to a normal view in 2.5 s.
- **Roll cut**: roll 0 to 170 over 0.5 s, hard cut, next shot rolls -170 to 0.
- **Pull back** to the globe; the logo fades in on it.
- Motion blur by averaging up to 14 camera positions per frame.

It took 4 minutes to render. Not done: speed ramps, words over the moves,
moving any of it into `reframe-360` or `trail-video`. `reframe-360` already
takes `roll` in its keyframes; it lacks the globe projection and the blur.
