import Toybox.Lang;
import Toybox.Math;

// How far (0..0.999) the sweep is through the current second. ClockTime only has
// whole seconds, so the view stamps System.getTimer() when the second changes and
// measures from there. Clamped so a late frame never runs into the next second
// (which would make the hand snap back) and never runs backwards.
function secFraction(nowMs as Number, secStartMs as Number) as Float {
    var f = (nowMs - secStartMs) / 1000.0;
    if (f < 0.0)   { return 0.0; }
    if (f > 0.999) { return 0.999; }
    return f;
}

// 0..1: how much a hand's clockwise facet faces the light, which falls from the
// upper left. The other facet gets 1 - this, so the bright side swaps as the hand turns.
function facetShade(angle as Float) as Float {
    return (0.5 - 0.46 * 0.7071 * (Math.cos(angle) + Math.sin(angle))).toFloat();   // 1.4.1: a touch more facet contrast
}

// Blend two 0xRRGGBB colours: k = 0 gives dark, k = 1 gives light.
function mixColor(dark as Number, light as Number, k as Float) as Number {
    var out = 0;
    for (var shift = 16; shift >= 0; shift -= 8) {
        var d = (dark >> shift) & 0xFF;
        var l = (light >> shift) & 0xFF;
        out |= (d + (l - d) * k + 0.5).toNumber() << shift;
    }
    return out;
}

// Battery power-reserve hand angle (radians, clockwise from 12 around its own pivot). The
// gauge is a quarter plate up-and-left of its pivot: 0 % points straight up (360 deg), where
// the grooves shrink to dots; 100 % points left (270 deg), where they are longest. Clamped.
function reserveAngle(pct as Numeric) as Float {
    var p = pct.toFloat();
    if (p < 0.0)   { p = 0.0; }
    if (p > 100.0) { p = 100.0; }
    return ((360.0 - 0.9 * p) * Math.PI / 180.0).toFloat();
}

// Lunar age 0..1 (0 new, 0.25 first quarter, 0.5 full) at a UTC time, from the Moon-Sun
// elongation with the main periodic terms (Meeus, Astronomical Algorithms, ch. 47/48).
// Within ~0.5 h of the published new/full moons; doubles keep the large angles exact.
function lunarAge(unixSeconds as Number) as Float {
    var t = (unixSeconds.toDouble() / 86400.0d + 2440587.5d - 2451545.0d) / 36525.0d;
    var d = 297.8501921d + 445267.1114034d * t - 0.0018819d * t * t;      // mean elongation
    var m = 357.5291092d + 35999.0502909d * t - 0.0001536d * t * t;       // Sun's mean anomaly
    var mp = 134.9633964d + 477198.8675055d * t + 0.0087414d * t * t;     // Moon's mean anomaly
    var r = Math.PI.toDouble() / 180.0d;
    var e = d + 6.289d * Math.sin(mp * r) - 2.100d * Math.sin(m * r) + 1.274d * Math.sin((2.0d * d - mp) * r)
        + 0.658d * Math.sin(2.0d * d * r) + 0.214d * Math.sin(2.0d * mp * r) + 0.110d * Math.sin(d * r);
    e = e - 360.0d * (e / 360.0d).toLong();
    if (e < 0.0d) { e += 360.0d; }
    return (e / 360.0d).toFloat();
}
