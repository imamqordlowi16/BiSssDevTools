---
name: horror-game
description: Design and build scarier horror games, especially browser/WebView2 games made with Three.js and Web Audio (like the "Malam Terakhir" game in ZeenIQ Dev Tools' Horor tab). Covers fear design (dread curve, scare timing, enemy fairness), procedural sound with Web Audio (drones, wind, creaks, whispers, heartbeat, stingers, reverb, 3D panning, muffling) and procedural visuals in Three.js (fog, flashlight, flicker, grain/vignette shaders, canvas textures) without asset files or paid services. Use when the user wants to make a horror game, scene, monster, jump scare, ambience or sound effect scarier, or asks to review a horror game's atmosphere.
---

# Horror game

Scary comes from anticipation, not from monsters. Build the *wait* first, then the payoff.

## Workflow

1. **Name the fear.** Ask (or infer) which one the scene sells: dread (slow, being watched), shock (jump scare), helplessness (chase, no weapon), or wrongness (familiar place, subtly off). One per scene.
2. **Draw the dread curve** before coding: calm, unease, build, peak, release, then a *lower* calm than before. Never stay at peak; fear numbs in about 20-40 s.
3. **Design the scare in 3 beats**: setup (a cue: sound, light change), delay (1.5-4 s of nothing - silence is the strongest tool), payoff. Use about 3 false alarms per real scare.
4. **Build senses in this order**: sound, then light, then visuals, then the monster model. A grey box with good audio is scarier than a detailed monster in a lit room.
5. **Make the enemy fair**: it telegraphs (sound before sight), the player can hide or escape, and death is understandable. Unfair death kills fear and creates frustration.
6. **Playtest with the checklist** at the end. Tune numbers, not features.

## Sound (Web Audio, no files)

Fear is around 70% audio. Layers: a constant **bed** (drone + wind), **events** (creaks, steps, whispers), **stingers** (scares), and the **player body** (heartbeat, breathing) rising with danger.

Rules:
- Go quiet before a scare: duck the bed 0.3-0.8 s before the stinger.
- Put sources in 3D (`PannerNode`, `panningModel = 'HRTF'`) and muffle through walls (lowpass 400-800 Hz).
- Randomize pitch (±5-10%) and timing so loops are never noticed.
- Infrasound-like lows (30-60 Hz) feel threatening even when barely heard.

Recipes (`ctx` = AudioContext, `out` = master gain, `noise` = AudioBuffer of white noise):

```js
// Drone: detuned low oscillators, slowly breathing lowpass
function drone(ctx, out) {
  const lp = ctx.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 180;
  const lfo = ctx.createOscillator(); lfo.frequency.value = 0.07;
  const lfoAmt = ctx.createGain(); lfoAmt.gain.value = 90;
  lfo.connect(lfoAmt).connect(lp.frequency); lfo.start();
  for (const f of [41, 43.3, 61.7]) {
    const o = ctx.createOscillator(); o.type = 'sawtooth'; o.frequency.value = f;
    const g = ctx.createGain(); g.gain.value = 0.05;
    o.connect(g).connect(lp); o.start();
  }
  lp.connect(out);
}

// Wind: looped noise through a wandering bandpass
function wind(ctx, out, noise) {
  const src = ctx.createBufferSource(); src.buffer = noise; src.loop = true;
  const bp = ctx.createBiquadFilter(); bp.type = 'bandpass'; bp.Q.value = 0.8;
  const lfo = ctx.createOscillator(); lfo.frequency.value = 0.11;
  const amt = ctx.createGain(); amt.gain.value = 300; bp.frequency.value = 500;
  lfo.connect(amt).connect(bp.frequency); lfo.start();
  const g = ctx.createGain(); g.gain.value = 0.12;
  src.connect(bp).connect(g).connect(out); src.start();
}

// Envelope helper for one-shots
function hit(ctx, node, peak, attack, decay, t = ctx.currentTime) {
  node.gain.setValueAtTime(0.0001, t);
  node.gain.exponentialRampToValueAtTime(peak, t + attack);
  node.gain.exponentialRampToValueAtTime(0.0001, t + attack + decay);
}

// Heartbeat: two low thumps ("lub-dub"); call faster as danger rises (60 -> 140 bpm)
function heartbeat(ctx, out) {
  for (const [delay, f] of [[0, 55], [0.18, 48]]) {
    const o = ctx.createOscillator(); o.frequency.value = f;
    const g = ctx.createGain(); o.connect(g).connect(out);
    const t = ctx.currentTime + delay; hit(ctx, g, 0.6, 0.01, 0.15, t);
    o.start(t); o.stop(t + 0.3);
  }
}

// Door/floor creak: sawtooth sliding in pitch through a resonant bandpass
function creak(ctx, out) {
  const o = ctx.createOscillator(); o.type = 'sawtooth';
  const t = ctx.currentTime, d = 0.6 + Math.random() * 0.8;
  o.frequency.setValueAtTime(70 + Math.random() * 30, t);
  o.frequency.linearRampToValueAtTime(140 + Math.random() * 80, t + d);
  const bp = ctx.createBiquadFilter(); bp.type = 'bandpass'; bp.frequency.value = 900; bp.Q.value = 12;
  const g = ctx.createGain(); o.connect(bp).connect(g).connect(out);
  hit(ctx, g, 0.25, 0.05, d); o.start(t); o.stop(t + d + 0.1);
}

// Whisper: noise through two formant bandpasses, choppy amplitude
function whisper(ctx, out, noise, pan = 0) {
  const src = ctx.createBufferSource(); src.buffer = noise;
  const g = ctx.createGain(); g.gain.value = 0;
  const p = ctx.createStereoPanner(); p.pan.value = pan;
  for (const f of [1200 + Math.random() * 400, 2600 + Math.random() * 600]) {
    const bp = ctx.createBiquadFilter(); bp.type = 'bandpass'; bp.frequency.value = f; bp.Q.value = 6;
    src.connect(bp).connect(g);
  }
  const t = ctx.currentTime;
  for (let i = 0; i < 8; i++) g.gain.setValueAtTime(Math.random() < 0.6 ? 0.15 : 0, t + i * 0.12);
  g.gain.setValueAtTime(0, t + 1);
  g.connect(p).connect(out); src.start(t); src.stop(t + 1.1);
}

// Stinger (jump scare): dissonant saw cluster + rising noise, instant attack
function stinger(ctx, out, noise) {
  const t = ctx.currentTime, g = ctx.createGain(); g.connect(out);
  for (const f of [233, 247, 311, 466]) {
    const o = ctx.createOscillator(); o.type = 'sawtooth'; o.frequency.value = f;
    o.connect(g); o.start(t); o.stop(t + 1.6);
  }
  const n = ctx.createBufferSource(); n.buffer = noise;
  const hp = ctx.createBiquadFilter(); hp.type = 'highpass';
  hp.frequency.setValueAtTime(200, t); hp.frequency.exponentialRampToValueAtTime(6000, t + 1.2);
  n.connect(hp).connect(g); n.start(t); n.stop(t + 1.6);
  hit(ctx, g, 0.5, 0.005, 1.5, t);
}

// Reverb: impulse response made of decaying noise (big empty house = 2.5-4 s)
function reverb(ctx, seconds = 3) {
  const len = ctx.sampleRate * seconds, ir = ctx.createBuffer(2, len, ctx.sampleRate);
  for (let c = 0; c < 2; c++) {
    const d = ir.getChannelData(c);
    for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, 3);
  }
  const conv = ctx.createConvolver(); conv.buffer = ir; return conv; // send 20-40% wet
}
```

Distance and walls: route each 3D source as `source -> lowpass (open: 20000 Hz, behind wall: 600 Hz) -> PannerNode(HRTF, refDistance 1, rolloffFactor 1.5) -> out`.

## Light and visuals (Three.js, no asset files)

- **Darkness with readable shapes**: very low ambient (`0.02-0.06`), one strong key light (the flashlight). The player must see silhouettes, not details.
- **Fog**: `scene.fog = new THREE.FogExp2(0x050507, 0.08-0.18)` and the same color for `renderer.setClearColor`. Fog hides the map edge and spawns.
- **Flashlight**: `SpotLight` attached to the camera, `angle 0.35-0.5`, `penumbra 0.4-0.6`, `decay 2`, slight sway from walking. Battery or flicker gives tension for free.
- **Flicker**: `light.intensity = base * (Math.random() < 0.03 ? 0.1 : 0.9 + Math.random() * 0.1)`; use it as a *cue* before events, not constantly.
- **Post effect shader** (one full-screen pass): film grain, vignette, slight chromatic aberration, rising with danger. Render at 0.6-0.8 resolution scale for a grimy look and speed.
- **Canvas textures**: draw stains, peeling wallpaper, scratches or writing on a `<canvas>` and use `THREE.CanvasTexture` - no image files.
- **Wrongness**: move or swap one object when the player looks away (check camera frustum), doors that were open are now closed, a figure at the end of the corridor that is gone after a flicker.

## Enemy design

- Senses: hearing radius (running is loud, crouching quiet) and a sight cone blocked by walls. Expose both to the player through sound.
- States: wander, investigate the last noise, chase, lose interest after 6-10 s without contact. A chase must be escapable.
- Telegraph: the player hears the enemy before seeing it; footsteps and voice get louder and less muffled as it approaches.
- Grace: never spawn in view, give 1-2 s of reaction before a hit, and avoid checkpoints that force replaying long safe stretches.

## Review checklist

- [ ] Each scene has one named fear and a dread curve with real quiet moments.
- [ ] Every real scare has setup, a delay with silence, and a payoff; there are false alarms.
- [ ] Ambient bed is always present; nothing loops noticeably; 3D sources pan and muffle.
- [ ] Darkness still shows silhouettes; fog color matches the clear color.
- [ ] The enemy telegraphs by sound, chases are escapable, deaths feel fair.
- [ ] Heartbeat/breathing/grain intensity follow the danger level.
- [ ] Runs smoothly in WebView2 (watch draw calls, lights with shadows, audio nodes left running: stop and disconnect one-shots).
