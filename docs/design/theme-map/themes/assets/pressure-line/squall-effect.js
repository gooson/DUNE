/* A single, hand-drawn pressure arc for the cabin study. Progress is 0..1 over 1.2 s. */
(function () {
  'use strict';

  const clamp = (value, low, high) => Math.min(high, Math.max(low, value));
  const smooth = value => {
    const t = clamp(value, 0, 1);
    return t * t * (3 - 2 * t);
  };
  const easeOut = value => 1 - Math.pow(1 - clamp(value, 0, 1), 3);

  // Follow the lower foreground sweep and hooked tip of the painted impact cel.
  const arc = [
    [[-.025,.88],[.13,.635],[.245,.654],[.41,.757]],
    [[.41,.757],[.54,.838],[.665,.786],[.77,.705]],
    [[.77,.705],[.91,.60],[1.045,.39],[.98,.166]]
  ];
  function center(t, width, height) {
    const segment = t < .41 ? 0 : t < .77 ? 1 : 2;
    const [a,b,c,d] = arc[segment];
    const local = segment === 0 ? t / .41 : segment === 1 ? (t - .41) / .36 : (t - .77) / .23;
    const u = 1 - local;
    const mix = i => u*u*u*a[i] + 3*u*u*local*b[i] + 3*u*local*local*c[i] + local*local*local*d[i];
    return { x: width * mix(0), y: height * mix(1) };
  }

  function edge(t, side, width, height, scale, lag) {
    const p = center(t, width, height);
    const a = center(clamp(t - 0.002, 0, 1), width, height);
    const b = center(clamp(t + 0.002, 0, 1), width, height);
    const distance = Math.hypot(b.x - a.x, b.y - a.y) || 1;
    const normalX = -(b.y - a.y) / distance;
    const normalY = (b.x - a.x) / distance;
    const envelope = Math.pow(Math.sin(Math.PI * clamp(t, 0, 1)), 0.77);
    const hand = 1 + 0.075 * Math.sin(t * 31 + 0.6) + 0.027 * Math.sin(t * 87);
    const radius = Math.min(height * 0.075, width * 0.105) * envelope * hand * scale * (1 - t * 0.72);
    return {
      x: p.x + normalX * radius * side - normalX * lag,
      y: p.y + normalY * radius * side - normalY * lag
    };
  }

  function ribbon(ctx, width, height, end, scale, lag) {
    const count = Math.max(12, Math.ceil(end * 76));
    ctx.beginPath();
    for (let i = 0; i <= count; i++) {
      const t = end * i / count;
      const tip = smooth(clamp((end - t) / 0.095, 0, 1));
      const point = edge(t, 1, width, height, scale * tip, lag);
      if (i === 0) ctx.moveTo(point.x, point.y);
      else ctx.lineTo(point.x, point.y);
    }
    for (let i = count; i >= 0; i--) {
      const t = end * i / count;
      const tip = smooth(clamp((end - t) / 0.095, 0, 1));
      const point = edge(t, -1, width, height, scale * tip, lag);
      ctx.lineTo(point.x, point.y);
    }
    ctx.closePath();
  }

  function strokeEdge(ctx, width, height, start, end, side, offset, color, thickness) {
    if (end <= start) return;
    ctx.beginPath();
    const count = Math.max(2, Math.ceil((end - start) * 72));
    for (let i = 0; i <= count; i++) {
      const t = start + (end - start) * i / count;
      const point = edge(t, side, width, height, 1, offset);
      if (i === 0) ctx.moveTo(point.x, point.y);
      else ctx.lineTo(point.x, point.y);
    }
    ctx.strokeStyle = color;
    ctx.lineWidth = thickness;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.stroke();
  }

  function drawHeld(ctx, width, height, end, opacity, tail) {
    if (end <= 0 || opacity <= 0) return;
    ctx.save();
    ctx.globalAlpha = opacity;

    // A soft, ink-dark displacement is close to the solid form, not a glow.
    ribbon(ctx, width, height, end, 1.37, -height * 0.014);
    ctx.fillStyle = 'rgba(40, 8, 18, 0.34)';
    ctx.fill();

    ribbon(ctx, width, height, end, 1, 0);
    const pigment = ctx.createLinearGradient(0, height * 0.47, 0, height * 0.85);
    pigment.addColorStop(0, '#f1a49a');
    pigment.addColorStop(0.21, '#cd5d55');
    pigment.addColorStop(0.48, '#ae3338');
    pigment.addColorStop(0.76, '#681f31');
    pigment.addColorStop(1, '#370e20');
    ctx.fillStyle = pigment;
    ctx.fill();

    ctx.save();
    ribbon(ctx, width, height, end, 1, 0);
    ctx.clip();
    // Interior brush marks bend with the same physical arc.
    for (let i = 0; i < 3; i++) {
      strokeEdge(ctx, width, height, 0.13 + i * 0.035, Math.min(end, 0.88 - i * 0.025),
        0.33 - i * 0.28, 0, i === 0 ? 'rgba(255, 190, 155, 0.18)' : 'rgba(48, 8, 29, 0.21)',
        Math.max(0.7, height * (0.006 - i * 0.001)));
    }
    ctx.restore();

    const edgeEnd = Math.min(end - 0.025, 0.955);
    if (edgeEnd > 0.10) {
      strokeEdge(ctx, width, height, 0.10, edgeEnd, -0.94, 0,
        'rgba(255, 231, 199, 0.78)', Math.max(1.15, Math.min(2.7, height * 0.0036)));
      strokeEdge(ctx, width, height, 0.15, Math.min(edgeEnd, 0.90), 1.01, 0,
        'rgba(73, 11, 31, 0.72)', Math.max(1.4, height * 0.005));
    }

    // Connected trailing strokes settle a fraction of a beat behind the heavy form.
    const wake = tail * opacity;
    if (wake > 0.01) {
      ctx.globalAlpha = wake * 0.47;
      strokeEdge(ctx, width, height, 0.055, Math.min(0.81, end - 0.05), 1.52,
        -height * 0.048, '#9b4b4b', Math.max(1.3, height * 0.011));
      ctx.globalAlpha = wake * 0.33;
      strokeEdge(ctx, width, height, 0.08, Math.min(0.69, end - 0.11), 1.86,
        -height * 0.081, '#e0a591', Math.max(0.8, height * 0.0035));
    }

    // A few deterministic torn fibers; no random sampling or temporal sparkle.
    if (end > 0.4) {
      ctx.globalAlpha = opacity * Math.min(0.34, tail * 0.4);
      ctx.strokeStyle = '#d89080';
      ctx.lineWidth = Math.max(0.65, height * 0.0017);
      for (let i = 0; i < 11; i++) {
        const t = 0.13 + i * 0.073;
        if (t >= end - 0.07) break;
        const p = edge(t, 1.33 + (i % 3) * 0.17, width, height, 1, 0);
        const length = height * (0.008 + (i % 4) * 0.003);
        ctx.beginPath();
        ctx.moveTo(p.x, p.y);
        ctx.lineTo(p.x - length * 0.7, p.y + length * 0.7);
        ctx.stroke();
      }
    }
    ctx.restore();
  }

  window.drawCabinImpact = function drawCabinImpact(canvas, progress) {
    if (!canvas || typeof canvas.getContext !== 'function') return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    const rect = canvas.getBoundingClientRect();
    const width = canvas.clientWidth || rect.width || canvas.width;
    const height = canvas.clientHeight || rect.height || canvas.height;
    if (!width || !height) return;
    const dpr = clamp(window.devicePixelRatio || 1, 1, 2);
    const pixelWidth = Math.round(width * dpr);
    const pixelHeight = Math.round(height * dpr);
    if (canvas.width !== pixelWidth || canvas.height !== pixelHeight) {
      canvas.width = pixelWidth;
      canvas.height = pixelHeight;
    }
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, pixelWidth, pixelHeight);
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

    const artWidth = Math.max(width, height * 1.5);
    const artHeight = artWidth / 1.5;
    const crop = canvas.closest('.sample-head') ? .39 : .5;
    ctx.translate((width - artWidth) / 2, (height - artHeight) * crop);
    const p = clamp(Number(progress) || 0, 0, 1);
    if (p === 0 || p === 1) return;
    if (p < 0.16) {
      // A barely visible compression before the one decisive movement.
      if (p > 0.10) drawHeld(ctx, artWidth, artHeight, 0.12, smooth((p - 0.10) / 0.06) * 0.24, 0);
      return;
    }
    const advance = easeOut((p - 0.16) / 0.18);
    const end = Math.max(0.12, advance);
    const fade = p < 0.44 ? 1 : 1 - smooth((p - 0.44) / 0.51);
    const wake = smooth((p - 0.22) / 0.14) * (1 - smooth((p - 0.64) / 0.29));
    drawHeld(ctx, artWidth, artHeight, end, fade, wake);
  };
})();
