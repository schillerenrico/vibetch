#version 460 core
#include <flutter/runtime_effect.glsl>

// Weicher Strich über dem Bild. Mischt man grelle Farben wie Grün und Blau
// direkt, wird der Übergang dunkel und schmutzig, in linearem Licht dagegen
// weißlich. Wo sich die Farbtöne kreuzen, wird deshalb dazwischen gemischt, wie
// Photoshop es bei Textkanten macht: Die Helligkeit läuft gleichmäßig über.
//
// Ausgegeben wird nur die Helligkeit, die dem normal gezeichneten Strich dort
// fehlt. Sie wird zu ihm addiert, überall sonst bleibt er unverändert.

precision highp float;

uniform vec2 uSize;        // Ausschnitt mit dem Strich
uniform vec2 uOffset;      // seine Lage in uUnder
uniform vec2 uUnderSize;
uniform vec3 uInk;
uniform sampler2D uMask;   // Deckkraft des Strichs
uniform sampler2D uUnder;  // Bild darunter

out vec4 fragColor;

const float kGamma = 1.45;

vec3 encode(vec3 c) {
  c = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
  return pow(c, vec3(1.0 / kGamma));
}

vec3 decode(vec3 c) {
  c = pow(c, vec3(kGamma));
  return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055,
             step(0.0031308, c));
}

float largest(vec3 c) { return max(c.r, max(c.g, c.b)); }

void main() {
  vec2 at = FlutterFragCoord().xy;
  float cover = texture(uMask, at / uSize).a;
  vec4 under = texture(uUnder, (at + uOffset) / uUnderSize);
  float alpha = cover + under.a * (1.0 - cover);
  // Ohne vorzeitiges return, damit kommen manche Windows-Treiber nicht zurecht.
  float visible = step(0.0001, min(cover, under.a));
  vec3 below = min(under.rgb / max(under.a, 0.0001), 1.0);
  float t = cover / max(alpha, 0.0001);

  // Auf Weiß, Schwarz und Grau ändern sich alle Kanäle in eine Richtung, dort
  // bleibt es bei der einfachen Mischung.
  float up = largest(max(uInk - below, 0.0));
  float down = largest(max(below - uInk, 0.0));
  float crossing = min(up, down) / max(max(up, down), 0.001);

  vec3 plain = mix(below, uInk, t);
  vec3 light = decode(mix(encode(below), encode(uInk), t));
  fragColor = vec4(max(light - plain, 0.0) * crossing * alpha * visible, 0.0);
}
