#version 460 core
// 悬浮底栏的玻璃主体：边缘折射 + 三层混色。输入是已经模糊过的屏幕内容。
//
// 移植自 miuix（https://github.com/compose-miuix-ui/miuix）的 GlassShader / MaterialAgsl，
// Copyright 2026, compose-miuix-ui contributors，SPDX-License-Identifier: Apache-2.0。
// 有改动：由 AGSL 改写为 GLSL，只保留胶囊外形、折射和底栏用到的混色模式。
precision highp float;

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;    // 由引擎写入：输入纹理尺寸
uniform vec4 uRect;    // 底栏在屏幕上的位置和尺寸，物理像素
uniform vec2 uLens;    // 折射边带宽度、玻璃厚度，物理像素；宽度为 0 时不折射
uniform float uDark;
uniform sampler2D uTexture;

out vec4 fragColor;

vec3 tap(vec2 p) {
  vec2 uv = clamp(p / uSize, vec2(0.0), vec2(1.0));
  return texture(uTexture, uv).rgb;
}

float capsule(vec2 local) {
  vec2 b = uRect.zw * 0.5;
  float r = min(b.x, b.y);
  vec2 d = abs(local - b) - b + r;
  return min(max(d.x, d.y), 0.0) + length(max(d, vec2(0.0))) - r;
}

float smooth5(float t) {
  t = clamp(mix(0.5, 1.0, t), 0.0, 1.0);
  t = t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
  return (t - 0.5) * 2.0;
}

const float kPow = 4.0;
const float kIor = 3.0;

float edgeCurve(float x) {
  if (x >= 0.85) return 1.0;
  return 1.0 - pow(1.0 - smooth5(sqrt(clamp(x, 0.0, 1.0))), kPow);
}

float edgeSlope(float x) {
  if (x >= 0.85) return 0.0;
  float t = sqrt(clamp(x, 0.000001, 1.0));
  float u = 0.5 + 0.5 * t;
  float um = u - 1.0;
  return kPow * pow(max(1.0 - smooth5(t), 0.0), kPow - 1.0) * 15.0 * u * u * um * um / t;
}

float lum(vec3 c) { return dot(c, vec3(0.3, 0.59, 0.11)); }

vec3 setLum(vec3 c, float l) {
  c += l - lum(c);
  float n = min(min(c.r, c.g), c.b);
  float x = max(max(c.r, c.g), c.b);
  if (n < 0.0) c = l + (c - l) * l / max(l - n, 0.0001);
  if (x > 1.0) c = l + (c - l) * (1.0 - l) / max(x - l, 0.0001);
  return c;
}

float softLight(float d, float s) {
  float dd = (d <= 0.25) ? ((16.0 * d - 12.0) * d + 4.0) * d : sqrt(d);
  return (s <= 0.5) ? d - (1.0 - 2.0 * s) * d * (1.0 - d) : d + (2.0 * s - 1.0) * (dd - d);
}

vec3 hardLight(vec3 d, vec3 s) {
  return mix(1.0 - 2.0 * (1.0 - s) * (1.0 - d), 2.0 * s * d, step(s, vec3(0.5)));
}

// miuix PuredThinGlassLight / PuredThinGlassDark
vec3 material(vec3 d) {
  if (uDark > 0.5) {
    d = clamp(d - 0.102, 0.0, 1.0);
    d = clamp(mix(d, setLum(d, 0.337), 0.4), 0.0, 1.0);
    return clamp(mix(d, hardLight(vec3(0.247), d), 0.6), 0.0, 1.0);
  }
  d = clamp(d - 0.0196, 0.0, 1.0);
  d = mix(d, vec3(softLight(d.r, 1.0), softLight(d.g, 1.0), softLight(d.b, 1.0)), 0.6);
  return clamp(mix(d, hardLight(d, vec3(1.0)), 0.4), 0.0, 1.0);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 source = p;
  if (uLens.x > 0.0) {
    vec2 local = p - uRect.xy;
    float depth = clamp(-capsule(local) / uLens.x, 0.0, 1.0);
    float shaped = edgeCurve(depth);
    if (shaped < 1.0) {
      vec2 g = vec2(
        capsule(local + vec2(0.5, 0.0)) - capsule(local - vec2(0.5, 0.0)),
        capsule(local + vec2(0.0, 0.5)) - capsule(local - vec2(0.0, 0.5)));
      float len = length(g);
      if (len > 0.0001) {
        vec3 normal = normalize(vec3(g / len * edgeSlope(depth), 1.0));
        vec3 bent = refract(vec3(0.0, 0.0, -1.0), normal, 1.0 / kIor);
        source += bent.xy * mix((uLens.y - uLens.x) * 2.0, uLens.y * 2.0, shaped);
      }
    }
  }
  // 轻微抖动，避免大面积模糊出现色带。
  float noise = fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
  fragColor = vec4(clamp(material(tap(source)) + noise * 0.0045, 0.0, 1.0), 1.0);
}
