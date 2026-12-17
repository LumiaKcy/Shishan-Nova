#version 460 core
// 玻璃棱边：一圈细描边，加上、下两个方向光照亮的弧。以相加方式叠在玻璃上。
//
// 移植自 miuix 的 EdgeStrokeShader（EdgePeak.Vertical），
// Copyright 2026, compose-miuix-ui contributors，SPDX-License-Identifier: Apache-2.0。
// 有改动：由 AGSL 改写为 GLSL，只保留胶囊外形。
precision highp float;

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec2 uBand;    // 描边宽度、棱边深度
uniform float uBase;   // 描边强度
uniform float uPixel;  // 一个物理像素对应的逻辑长度
uniform vec4 uLight1;  // 单位方向 xyz、强度
uniform vec4 uLight2;

out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 b = uSize * 0.5;
  float r = min(b.x, b.y);
  vec2 q = abs(p - b);
  vec2 e = q - b + r;
  float d = min(max(e.x, e.y), 0.0) + length(max(e, vec2(0.0))) - r;
  float inner = max(uBand.y, 0.1);
  float aa = max(uPixel, 0.0001);

  float band = smoothstep(-uBand.x, -uBand.x + aa, d);
  float light = uBase * band * band;

  float depth = smoothstep(-inner, 0.0, d);
  vec3 point = vec3(q, -sqrt(max(inner * inner - depth * depth * uPixel * uPixel, 0.0)));
  vec2 ref = min(b - r, q);
  vec2 to = q - ref;
  float len = length(to);
  ref += (len > 0.0001 ? to / len : vec2(0.0, 1.0)) * (r - inner);
  if (d > -inner) {
    vec3 n = normalize(point - vec3(ref, 0.0));
    n.xy *= sign(p - b);
    float a = clamp(dot(n, uLight1.xyz) * -n.y, 0.0, 1.0);
    float c = clamp(dot(n, uLight2.xyz) * n.y, 0.0, 1.0);
    light += a * a * uLight1.w + c * c * uLight2.w;
  }
  light = clamp(light * clamp(0.5 - d / aa, 0.0, 1.0), 0.0, 1.0);
  fragColor = vec4(light);
}
