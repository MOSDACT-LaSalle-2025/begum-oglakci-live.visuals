import ddf.minim.*;
import ddf.minim.analysis.*;
import java.util.ArrayList;

Minim minim;
AudioPlayer player;
FFT fft;

float angle = 0;
float baseZoom = 1.0;
float scaleFactor = 1.0;
float zoomSpeed = 0.01;

// Fade control
float alpha = 255;
float targetAlpha = 255;
float fadeSpeed = 2;

// Motif color (HSB)
color motifColor;

// Global effect flags
boolean strobe = false;
boolean speedBurst = false;
boolean bwStrobeActive = false; // Z → white/blue strobe (hold)

// Mode flags (hold to activate)
boolean multiMandalaActive = false;   // B → square mandala (half of the slices filled)
boolean squareMandalaActive = false;  // V → square mandala (all slices outline)
boolean spiralMandalaActive = false;  // C → single center spiral
boolean multiRandomMandalaActive = false; // X → show 5–10 clones of the *current* active mode

// Random clone list for X mode
ArrayList<MandalaInstance> randomMandalas = new ArrayList<MandalaInstance>();

// Blackout mode
boolean blackoutActive = false;

// Center rays mode (M: hold)
boolean coreOnlyActive = false;

// Extra rays mode (N toggle while holding key)
boolean extraRaysActive = false;
ArrayList<Float> extraRings = new ArrayList<Float>();
int lastRingTime = 0; // millis() ticker

// --- Clone container for X mode ---
class MandalaInstance {
  float x, y, scale;
  MandalaInstance(float x, float y, float scale) {
    this.x = x;
    this.y = y;
    this.scale = scale;
  }
}

void setup() {
  fullScreen(P3D);
  minim = new Minim(this);
  player = minim.loadFile("thunder2.mp3");
  player.play();

  fft = new FFT(player.bufferSize(), player.sampleRate());

  smooth();
  colorMode(HSB, 360, 100, 100);
  noFill();
  motifColor = color(0, 0, 100);
}

void draw() {
  // --- BLACKOUT ---
  if (blackoutActive) {
    background(0);
    return;
  }

  float time = millis() * 0.001;

  // --- FFT analysis ---
  fft.forward(player.mix);
  float bass   = fft.calcAvg(20, 100);
  float mid    = fft.calcAvg(100, 2000);
  float treble = fft.calcAvg(2000, 8000);

  // --- Dynamic motif color selection ---
  float glowHue = (frameCount * 0.5) % 360;
  if (bwStrobeActive) {
    if (frameCount % 6 < 3) motifColor = color(0, 0, 100); // white
    else motifColor = color(200, 100, 100);                 // blue
  } else {
    motifColor = color(glowHue, 100, 100);
  }

  // --- Background ---
  if (strobe && frameCount % 10 < 5) {
    background(0, 0, 100);
  } else {
    color baseBlack = color(0, 0, 0);
    color tinted = lerpColor(baseBlack, motifColor, 0.05);
    background(tinted);
  }

  // --- Zoom ---
  if (keyPressed) {
    if (key == 's' || key == 'S') baseZoom += zoomSpeed;
    if (key == 'd' || key == 'D') baseZoom -= zoomSpeed;
  }
  baseZoom = constrain(baseZoom, 0.3, 4.0);
  float bassPulse = 1 + bass * 0.002;
  scaleFactor = baseZoom * bassPulse;

  // --- Rotation ---
  float rotationAngle = angle;
  if (speedBurst) rotationAngle *= 20.0;
  angle += 0.01;

  // =========== RENDER LOGIC ===========

  // 1) If X mode is active: draw 5–10 clones of the *currently active* mode.
  if (multiRandomMandalaActive) {
    for (MandalaInstance m : randomMandalas) {
      pushMatrix();
      translate(m.x, m.y);
      scale(m.scale * scaleFactor * 0.6);
      rotateZ(rotationAngle);

      drawCurrentModeInstance(bass, mid, treble, time, rotationAngle);

      popMatrix();
    }
  } 
  // 2) Else: draw the normal single/ring layout depending on the active mode
  else {
    if (spiralMandalaActive) {
      // Single center spiral
      pushMatrix();
      translate(width/2f, height/2f, 0);
      scale(scaleFactor);
      rotateZ(rotationAngle);
      drawSpiralMandala(bass, mid, treble, time, rotationAngle);
      popMatrix();

    } else if (multiMandalaActive || squareMandalaActive) {
      // Classic 8-piece ring layout for B/V
      int count = 8;
      float ringR = min(width, height) * 0.22;
      for (int i = 0; i < count; i++) {
        pushMatrix();
        float a = TWO_PI / count * i;
        float x = cos(a) * ringR;
        float y = sin(a) * ringR;
        translate(width/2f + x, height/2f + y, 0);
        scale(scaleFactor * 0.8);
        rotateZ(rotationAngle);

        if (multiMandalaActive) {
          // B → square mandala, half slices filled, opposite angle offset
          drawSquareMandala(bass, mid, treble, time, PI/4, true);
        } else if (squareMandalaActive) {
          // V → square mandala, outline only
          drawSquareMandala(bass, mid, treble, time, 0, false);
        }
        popMatrix();
      }

    } else {
      // Default: single normal mandala at center
      pushMatrix();
      translate(width/2f, height/2f, 0);
      scale(scaleFactor);
      rotateZ(rotationAngle);
      drawMandala(bass, mid, treble, time);
      popMatrix();
    }
  }
}

// Draw a single instance of the *current* mode at origin (used by X clones)
void drawCurrentModeInstance(float bass, float mid, float treble, float time, float rotationAngle) {
  if (spiralMandalaActive) {
    drawSpiralMandala(bass, mid, treble, time, rotationAngle);
  } else if (multiMandalaActive) {
    drawSquareMandala(bass, mid, treble, time, PI/4, true);   // B style
  } else if (squareMandalaActive) {
    drawSquareMandala(bass, mid, treble, time, 0, false);     // V style
  } else {
    drawMandala(bass, mid, treble, time);                     // Default
  }
}

// --- Normal mandala (detailed) ---
void drawMandala(float bass, float mid, float treble, float time) {
  if (alpha < targetAlpha) alpha += fadeSpeed;
  if (alpha > targetAlpha) alpha -= fadeSpeed;
  alpha = constrain(alpha, 0, 255);

  float alphaPulse = alpha * (0.85 + 0.15 * sin(time*2)) + treble * 2;
  alphaPulse = constrain(alphaPulse, 0, 255);
  stroke(motifColor, alphaPulse);

  float S = min(width, height) * 0.45f * 2.0; 
  float strokeBoost = treble * 0.01;

  if (coreOnlyActive) {
    strokeWeight(0.8f + strokeBoost);
    float bassPulse = 1 + bass * 0.002;
    radiatingRays(S*0.02f * bassPulse, S*0.12f * bassPulse, 36, time);

    if (extraRaysActive) {
      if (millis() - lastRingTime > 250) {
        extraRings.add(0.02f * bassPulse);
        lastRingTime = millis();
      }
      for (int i = extraRings.size()-1; i >= 0; i--) {
        float r = extraRings.get(i);
        float grow = r + 0.01;
        extraRings.set(i, grow);

        strokeWeight(0.5f + strokeBoost);
        radiatingRays(S*grow, S*(grow+0.1f), 36, time);

        if (grow > 6.4) {
          extraRings.remove(i);
        }
      }
    }
    return;
  }

  float pulse1 = 1 + 0.05 * sin(time*2) + mid * 0.0005;
  float pulse2 = 1 + 0.07 * cos(time*1.5) + mid * 0.0005;

  strokeWeight(1.2f + strokeBoost);
  circleRing(S*0.95f * pulse1);
  spikyRing(S*0.75f, S*0.95f, 80, 15f, 6, 0.1f, time, mid);

  strokeWeight(1.0f + strokeBoost);
  circleRing(S*0.65f * pulse2);
  spikyRing(S*0.55f, S*0.65f, 90, 12f, 4, 0.1f, time, mid);

  strokeWeight(1.0f + strokeBoost);
  radialHatchBand(S*0.45f, S*0.55f, 120, 0.0f);

  strokeWeight(1.0f + strokeBoost);
  starZigZag(S*0.35f, S*0.45f, 60, 0.65f);

  strokeWeight(1.0f + strokeBoost);
  spikyRing(S*0.25f, S*0.35f, 48, 14f, 3, 0.1f, time, mid);

  strokeWeight(1.0f + strokeBoost);
  starPolygonRing(S*0.18f, S*0.25f, 32);

  strokeWeight(1.0f + strokeBoost);
  tinyStar(12, S*0.15f, S*0.07f);

  strokeWeight(0.8f + strokeBoost);
  float bassPulse2 = 1 + bass * 0.002;
  radiatingRays(S*0.02f * bassPulse2, S*0.12f * bassPulse2, 36, time);
}

// --- Square mandala (supports outline or half-filled variant) ---
void drawSquareMandala(float bass, float mid, float treble, float time, float angleOffset, boolean filledMode) {
  float alphaPulse = alpha * (0.85 + 0.15 * sin(time*2)) + treble * 2;
  alphaPulse = constrain(alphaPulse, 0, 255);

  float S = min(width, height) * 0.35f * 2.0;
  float strokeBoost = treble * 0.01;

  int slices = 6;
  float step = TWO_PI / slices;
  float pulse = 1 + 0.1 * cos(time*2 + mid*0.01);

  strokeWeight(1.5f + strokeBoost);

  for (int i = 0; i < slices; i++) {
    float th1 = i * step + angleOffset;
    float th2 = (i+1) * step + angleOffset;
    PVector c = new PVector(0, 0);
    PVector p1 = polar(S * pulse, th1);
    PVector p2 = polar(S * pulse, th2);

    if (filledMode && i % 2 == 0) {
      // Filled slices (one filled, one empty cadence)
      noStroke();
      fill(motifColor, alphaPulse * 0.3); // opacity for filled triangles
      beginShape();
      vertex(c.x, c.y);
      vertex(p1.x, p1.y);
      vertex(p2.x, p2.y);
      endShape(CLOSE);
    } else {
      // Outline-only slices
      noFill();
      stroke(motifColor, alphaPulse);
      line(c.x, c.y, p1.x, p1.y);
      line(c.x, c.y, p2.x, p2.y);
      line(p1.x, p1.y, p2.x, p2.y);
    }
  }
}

// --- Spiral mandala (centered, rotating with mandala speed) ---
void drawSpiralMandala(float bass, float mid, float treble, float time, float rotationAngle) {
  float S = min(width, height) * 0.4f * 2.0;
  int points = 400;
  int turns = 8; // increase for tighter spiral
  float spacing = S / points;

  float alphaPulse = alpha * (0.8 + 0.2 * sin(time*2)) + treble * 2;
  alphaPulse = constrain(alphaPulse, 0, 255);

  for (int layer = 0; layer < 4; layer++) {
    float offset = layer * 0.3f;
    stroke(motifColor, alphaPulse - layer*30);
    strokeWeight(1.5f + treble*0.01 + layer*0.2);

    beginShape();
    for (int i = 0; i < points; i++) {
      float r = i * spacing * (1 + 0.003 * bass);
      r += sin(i*0.05 + time*3 + layer) * (5 + mid*0.01);
      float th = i * TWO_PI * turns / points + rotationAngle + offset;
      float x = cos(th) * r;
      float y = sin(th) * r;
      vertex(x, y);
    }
    endShape();
  }
}

// --- Random clone placement for X mode (non-overlapping scatter) ---
void generateRandomMandalas() {
  randomMandalas.clear();

  // How many clones
  int count = int(random(5, 11));

  // Base distance to avoid overlaps; scaled by instance sizes
  float baseDist = min(width, height) * 0.22;

  // Screen margins to keep instances fully visible
  float margin = min(width, height) * 0.18;

  int attempts = 0;
  while (randomMandalas.size() < count && attempts < 2000) {
    float s = random(0.5, 0.9);
    float x = random(margin, width - margin);
    float y = random(margin, height - margin);

    boolean overlaps = false;
    for (MandalaInstance m : randomMandalas) {
      // Adaptive separation based on scale (coarse but effective)
      float needed = baseDist * 0.8 * ( (s + m.scale) * 0.5 );
      if (dist(x, y, m.x, m.y) < needed) {
        overlaps = true;
        break;
      }
    }

    if (!overlaps) {
      randomMandalas.add(new MandalaInstance(x, y, s));
    }
    attempts++;
  }
}

// --- Utility: radial rays band ---
void radiatingRays(float innerR, float outerR, int rays, float time) {
  float step = TWO_PI / rays;
  float pulse = 1 + 0.05 * sin(time * 3);
  for (int i = 0; i < rays; i++) {
    float th = i * step;
    PVector a = polar(innerR * pulse, th);
    PVector b = polar(outerR * pulse, th);
    line(a.x, a.y, b.x, b.y);
  }
}

// --- Utility: circle ring ---
void circleRing(float r) {
  ellipse(0, 0, r*2, r*2);
}

// --- Utility: spiky ring with hatch ---
void spikyRing(float r1, float r2, int n, float baseScale, int hatch, float hatchMargin, float time, float mid) {
  float step = TWO_PI / n;
  float baseA = step * baseScale;
  for (int i = 0; i < n; i++) {
    float th = i * step;
    float wave = sin(time*2 + i*0.3) * 10 + mid * 0.1;
    PVector tip   = polar(r2 + wave, th);
    PVector left  = polar(r1, th - baseA/2f);
    PVector right = polar(r1, th + baseA/2f);
    line(left.x, left.y, tip.x, tip.y);
    line(right.x, right.y, tip.x, tip.y);
    for (int h = 0; h < hatch; h++) {
      float t = map(h, 0, hatch-1, hatchMargin, 1.0f - hatchMargin);
      PVector a = lerpVec(left, tip, t);
      PVector b = lerpVec(right, tip, t);
      line(a.x, a.y, b.x, b.y);
    }
  }
}

// --- Utility: radial hatch band ---
void radialHatchBand(float rA, float rB, int rays, float jitter) {
  float step = TWO_PI / rays;
  for (int i = 0; i < rays; i++) {
    float th = i * step;
    float ra = rA + (jitter == 0 ? 0 : random(-jitter, jitter));
    float rb = rB + (jitter == 0 ? 0 : random(-jitter, jitter));
    PVector p1 = polar(ra, th);
    PVector p2 = polar(rb, th);
    line(p1.x, p1.y, p2.x, p2.y);
  }
}

// --- Utility: star zig-zag ring ---
void starZigZag(float rIn, float rOut, int teeth, float baseScale) {
  float step = TWO_PI / teeth;
  float baseA = step * baseScale;
  for (int i = 0; i < teeth; i++) {
    float th = i * step;
    PVector a = polar(rIn, th - baseA/2f);
    PVector b = polar(rOut, th);
    PVector c = polar(rIn, th + baseA/2f);
    line(a.x, a.y, b.x, b.y);
    line(b.x, b.y, c.x, c.y);
  }
}

// --- Utility: star polygon ring ---
void starPolygonRing(float rIn, float rOut, int points) {
  float step = TWO_PI / points;
  for (int i = 0; i < points; i++) {
    float th1 = i * step;
    float th2 = th1 + step/2f;
    PVector p1 = polar(rIn, th1);
    PVector p2 = polar(rOut, th2);
    line(p1.x, p1.y, p2.x, p2.y);
  }
  circleRing(rIn);
  circleRing(rOut);
}

// --- Utility: tiny star center ---
void tinyStar(int rays, float outerR, float innerR) {
  float step = TWO_PI / rays;
  for (int i = 0; i < rays; i++) {
    float th = i * step;
    PVector a = polar(innerR, th);
    PVector b = polar(outerR, th);
    line(a.x, a.y, b.x, b.y);
  }
  circleRing(innerR);
  circleRing(outerR);
}

// --- Polar coordinate helper ---
PVector polar(float r, float a) {
  return new PVector(cos(a)*r, sin(a)*r);
}

// --- Linear interpolation for vectors ---
PVector lerpVec(PVector A, PVector B, float t) {
  return new PVector(A.x + (B.x - A.x)*t, A.y + (B.y - A.y)*t);
}

// ================= Key Controls =================
void keyPressed() {
  if (key == 'f' || key == 'F') targetAlpha = 0;
  if (key == 'g' || key == 'G') targetAlpha = 255;

  if (key == 'z' || key == 'Z') bwStrobeActive = true;

  if (key == 'b' || key == 'B') multiMandalaActive = true;
  if (key == 'v' || key == 'V') squareMandalaActive = true;
  if (key == 'c' || key == 'C') spiralMandalaActive = true;
  if (key == 'p' || key == 'P') speedBurst = true;

  if (key == 'x' || key == 'X') {
    multiRandomMandalaActive = true;
    generateRandomMandalas(); // compute positions/scales for the current mode clones
  }

  if (key == 'm' || key == 'M') coreOnlyActive = true;
  if (key == 'n' || key == 'N') extraRaysActive = true;
  if (key == 'o' || key == 'O') blackoutActive = true;
}

void keyReleased() {
  if (key == 'z' || key == 'Z') bwStrobeActive = false;
  if (key == 'm' || key == 'M') coreOnlyActive = false;
  if (key == 'n' || key == 'N') extraRaysActive = false;
  if (key == 'o' || key == 'O') blackoutActive = false;

  if (key == 'b' || key == 'B') multiMandalaActive = false;
  if (key == 'v' || key == 'V') squareMandalaActive = false;
  if (key == 'c' || key == 'C') spiralMandalaActive = false;
  if (key == 'p' || key == 'P') speedBurst = false;

  if (key == 'x' || key == 'X') multiRandomMandalaActive = false;
}
