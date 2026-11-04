import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Timer;
import Toybox.WatchUi;
import Toybox.ActivityMonitor;

// The watch face. Reads user settings each draw and renders either a digital or
// an analog layout, with a stripped-down look in always-on (low-power) mode to
// protect the Venu 3's AMOLED screen.
class VenuWatchFaceView extends WatchUi.WatchFace {

    // Justify text to the center both horizontally and vertically.
    private const CENTER = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
    private const GOLD = 0xD4AF37;     // title + date border

    // Sweep frame interval: ~20 steps a second. Raise it if the watch can't keep up.
    private const FRAME_MS = 50;

    // True while the watch is awake (high-power). In low power we draw less.
    private var _isAwake as Boolean = true;

    private var _timer as Timer.Timer?;              // drives the sweep while awake
    private var _layer as BufferedBitmapReference?;  // everything except the seconds hand
    private var _layerSec as Number = -1;            // the second _layer was drawn for
    private var _lastSec as Number = -1;
    private var _secStartMs as Number = 0;           // System.getTimer() when the second changed
    private var _tex as BitmapType?;                 // loaded dial texture (Dial Texture setting)
    private var _texId as Number = 0;
    private var _moonKey as Number = -1;             // the hour the lunar age was computed for
    private var _moonAge as Float = 0.0;             // 0 new, 0.5 full

    function initialize() {
        WatchFace.initialize();
    }

    function onLayout(dc as Dc) as Void {
    }

    function onShow() as Void {
    }

    // The system calls this ~once per second while awake and once per minute in
    // low power; while awake the sweep timer also calls it every FRAME_MS.
    function onUpdate(dc as Dc) as Void {
        var width = dc.getWidth();
        var height = dc.getHeight();
        var cx = width / 2;
        var cy = height / 2;

        // Read user settings (with safe fallbacks).
        var faceStyle  = getNumberSetting("FaceStyle", 0);
        var accent     = resolveAccent(getNumberSetting("AccentColor", 0));
        var showSecond = getBoolSetting("ShowSeconds", true);
        var showSteps  = getBoolSetting("ShowSteps", true);
        var showBattery= getBoolSetting("ShowBattery", true);
        var lowPower   = !_isAwake;

        // Watch faces may only animate while awake, so the sweep runs only then.
        if (!lowPower && faceStyle == 1 && showSecond) {
            if (_timer == null) {
                var t = new Timer.Timer();
                t.start(method(:onFrame), FRAME_MS, true);
                _timer = t;
            }
        } else {
            stopSweep();
        }

        if (faceStyle == 1) {
            drawAnalog(dc, cx, cy, showSecond, lowPower);
            return;
        }

        // Black background — essential for AMOLED battery life and always-on.
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        drawDigital(dc, cx, cy, height, accent, showSecond, showSteps, showBattery, lowPower);
    }

    function onFrame() as Void {
        WatchUi.requestUpdate();
    }

    private function stopSweep() as Void {
        var t = _timer;
        if (t != null) {
            t.stop();
            _timer = null;
        }
    }

    function onHide() as Void {
        stopSweep();
    }

    function onExitSleep() as Void {
        _isAwake = true;
        WatchUi.requestUpdate();
    }

    function onEnterSleep() as Void {
        _isAwake = false;
        stopSweep();
        WatchUi.requestUpdate();
    }

    // ---------------------------------------------------------------- DIGITAL

    private function drawDigital(dc as Dc, cx as Number, cy as Number, height as Number,
            accent as Number, showSecond as Boolean, showSteps as Boolean,
            showBattery as Boolean, lowPower as Boolean) as Void {

        // Date
        var now = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var dateStr = Lang.format("$1$, $2$ $3$", [now.day_of_week, now.month, now.day.format("%d")]);
        dc.setColor(lowPower ? Graphics.COLOR_DK_GRAY : Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy - (height * 0.22).toNumber(), Graphics.FONT_SMALL, dateStr, CENTER);

        // Time (HH:MM)
        var clock = System.getClockTime();
        var hour = clock.hour;
        if (!System.getDeviceSettings().is24Hour) {
            hour = hour % 12;
            if (hour == 0) { hour = 12; }
        }
        var timeStr = Lang.format("$1$:$2$", [hour.format("%02d"), clock.min.format("%02d")]);
        dc.setColor(lowPower ? Graphics.COLOR_DK_GRAY : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy, Graphics.FONT_NUMBER_THAI_HOT, timeStr, CENTER);

        // In always-on mode, stop here to keep lit pixels to a minimum.
        if (lowPower) {
            return;
        }

        // Seconds (only ticks while awake)
        if (showSecond) {
            dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy + (height * 0.13).toNumber(), Graphics.FONT_SMALL,
                clock.sec.format("%02d"), CENTER);
        }

        // Battery
        if (showBattery) {
            var battery = System.getSystemStats().battery;
            dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy + (height * 0.22).toNumber(), Graphics.FONT_SMALL,
                battery.toNumber().format("%d") + "%", CENTER);
        }

        // Steps
        if (showSteps) {
            var info = ActivityMonitor.getInfo();
            var stepCount = info.steps;
            var stepsText = "0";
            if (stepCount != null) {
                stepsText = stepCount.format("%d");
            }
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy + (height * 0.30).toNumber(), Graphics.FONT_TINY,
                stepsText + " steps", CENTER);
        }
    }

    // ----------------------------------------------------------------- ANALOG

    private function drawAnalog(dc as Dc, cx as Number, cy as Number,
            showSecond as Boolean, lowPower as Boolean) as Void {

        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);   // smooth, non-jagged edges
        }
        var radius = (cx < cy) ? cx : cy;
        var clock = System.getClockTime();
        // [light, dark] metal for every hand and the cap, from the Hand Color setting.
        var tones = handTones(getNumberSetting("HandColor", 4));

        // Always-on: the same face minus the seconds hand (the watch redraws only once a
        // minute here, so it would sit frozen). Nudged 2 px each minute in a square so no
        // pixel stays lit for long (AMOLED burn-in rule).
        if (lowPower) {
            var step = clock.min % 4;
            var ox = (step == 1 || step == 2) ? 2 : 0;
            var oy = (step >= 2) ? 2 : 0;
            drawStatic(dc, cx + ox, cy + oy, radius, clock, tones, false);   // no texture or plate: 10% rule
            drawCap(dc, cx + ox, cy + oy, tones);
            return;
        }

        // Everything but the seconds hand changes at most once a second, so it is drawn
        // into an offscreen layer once and copied on every sweep frame.
        var layer = getLayer(dc);
        if (layer == null) {
            drawStatic(dc, cx, cy, radius, clock, tones, true);
        } else {
            if (_layerSec != clock.sec) {
                var ldc = layer.getDc();
                if (ldc has :setAntiAlias) { ldc.setAntiAlias(true); }
                drawStatic(ldc, cx, cy, radius, clock, tones, true);
                _layerSec = clock.sec;
            }
            dc.drawBitmap(0, 0, layer);
        }

        if (showSecond) {
            var nowMs = System.getTimer();
            if (clock.sec != _lastSec) {
                _lastSec = clock.sec;
                _secStartMs = nowMs;
            }
            var sec = clock.sec + secFraction(nowMs, _secStartMs);
            drawSecondsHand(dc, cx, cy, radius, sec * (Math.PI / 30.0), tones[0], tones[1]);
        }

        drawCap(dc, cx, cy, tones);
    }

    // Centre pivot over the hands, layered like a movement: a thin dark gap around a polished
    // cap with a dark pin (the hand collet underneath is drawn with the hands).
    private function drawCap(dc as Dc, x as Number, y as Number, tones as Array<Number>) as Void {
        dc.setColor(mixColor(0x000000, tones[1], 0.55), Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 5.4);
        dc.setColor(mixColor(tones[1], tones[0], 0.92), Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 4);
        dc.setColor(mixColor(0x000000, tones[1], 0.35), Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 1.6);
    }

    // The offscreen layer lives in the graphics pool, which may purge it; recreate on demand.
    private function getLayer(dc as Dc) as BufferedBitmap? {
        var ref = _layer;
        var bmp = (ref != null) ? ref.get() : null;
        if (bmp == null && (Graphics has :createBufferedBitmap)) {
            ref = Graphics.createBufferedBitmap({:width => dc.getWidth(), :height => dc.getHeight()});
            _layer = ref;
            _layerSec = -1;
            bmp = ref.get();
        }
        return bmp as BufferedBitmap?;
    }

    // Dial (black, or the optional texture), markers, title, date, gauge, hour + minute hands.
    private function drawStatic(dc as Dc, cx as Number, cy as Number, radius as Number,
            clock as System.ClockTime, tones as Array<Number>, awake as Boolean) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (awake) {
            drawTexture(dc);
        }

        var markers = getBoolSetting("HourMarkers", false);
        if (markers) {
            drawMarkers(dc, cx, cy, radius, tones);
        }

        // Custom title near the top — text, size and visibility all from settings.
        if (getBoolSetting("ShowTitle", true)) {
            var title = getStringSetting("Title", "B H U V I");
            var nameY = cy - (radius * (markers ? 0.52 : 0.80)).toNumber();   // under the 12 baton
            var titleSize = getNumberSetting("TitleSize", 18);
            if (titleSize < 8)  { titleSize = 8; }
            if (titleSize > 40) { titleSize = 40; }
            var nameFont = Graphics.getVectorFont({:face => "RobotoRegular", :size => titleSize});
            dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
            if (nameFont != null) {
                dc.drawText(cx, nameY, nameFont, title, CENTER);
            } else {
                dc.drawText(cx, nameY, Graphics.FONT_XTINY, title, CENTER);
            }
        }

        // Date window — toggle-able.
        var now = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var compH = 34;

        // Date number window at 3 o'clock.
        if (getBoolSetting("ShowDate", true)) {
            var dateNum = now.day.format("%02d");
            var dateFont = Graphics.getVectorFont({:face => "RobotoRegular", :size => 24});
            if (dateFont == null) { dateFont = Graphics.FONT_MEDIUM; }
            var dateCX = cx + (radius * 0.60).toNumber();
            drawWindow(dc, dateCX, cy, 42, compH, dateNum, dateFont, getNumberSetting("DateStyle", 0), tones);
        }

        var moon = getBoolSetting("MoonPhase", true);   // on by default from 1.4.2
        if (moon) {
            drawMoon(dc, cx, cy, radius, tones, awake);
        }

        if (getBoolSetting("BatteryReserve", false)) {
            // Reserve Position: 0 automatic (10-11 when the moon is on, else 7-8), 1 lower left, 2 upper left.
            var pos = getNumberSetting("ReservePosition", 0);
            drawReserve(dc, cx, cy, radius, tones, awake, pos == 2 || (pos == 0 && moon));
        }

        drawHands(dc, cx, cy, radius, clock, tones[0], tones[1]);
    }

    // Date Style: 0 classic gold frame, 1 steel bevel, 2 white date wheel, 3 frameless.
    private function drawWindow(dc as Dc, x as Number, y as Number, w as Number, h as Number,
            text as String, font as FontType, style as Number, tones as Array<Number>) as Void {
        var light = tones[0];
        var dark = tones[1];
        var ink = Graphics.COLOR_WHITE;
        var l = x - w / 2;
        var t = y - h / 2;
        if (style == 1) {
            // Faceted frame in the hands' metal, 1.5 px each side of the edge so it never
            // dominates: lit top-left bevel, shaded bottom-right.
            var f = 1.5;
            dc.setColor(mixColor(dark, light, 0.3), Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[l - f, t - f], [l + w + f, t - f], [l + w + f, t + h + f], [l - f, t + h + f]]);
            dc.setColor(mixColor(dark, light, 0.78), Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[l - f, t + h + f], [l - f, t - f], [l + w + f, t - f],
                [l + w - f, t + f], [l + f, t + f], [l + f, t + h - f]]);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[l + f, t + f], [l + w - f, t + f], [l + w - f, t + h - f], [l + f, t + h - f]]);
        } else if (style == 2) {
            // White date wheel behind a thin polished frame, recessed: a soft shadow along the
            // inside top edge.
            dc.setColor(mixColor(dark, light, 0.6), Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(l - 1, t - 1, w + 2, h + 2, 3);
            dc.setColor(0xF2F1EC, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(l + 2, t + 2, w - 4, h - 4);
            var shade = [0xB9B8B3, 0xD2D1CC, 0xE4E3DE];
            for (var i = 0; i < 3; i++) {
                dc.setColor(shade[i], Graphics.COLOR_TRANSPARENT);
                dc.drawLine(l + 2, t + 2 + i, l + w - 2, t + 2 + i);
            }
            ink = 0x111111;
        } else if (style != 3) {
            dc.setColor(GOLD, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            dc.drawRoundedRectangle(l, t, w, h, 4);
        }
        dc.setColor(ink, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y + 1, font, text, CENTER);   // +1: the font's box sits a pixel high
    }

    // Dial Texture: 0 off, 1 mottled washi, 2 snowfall, 3 birch bark, 4 windswept. The images are the
    // "Bold" level; Texture Strength tints them darker (Subtle 35%, Medium 55%, Strong 75%).
    private function drawTexture(dc as Dc) as Void {
        var id = getNumberSetting("DialTexture", 0);
        if (id != _texId) {
            _tex = null;   // free the old one before loading the next
            _texId = id;
            if (id == 1) {
                _tex = WatchUi.loadResource(Rez.Drawables.TexWashi) as BitmapType;
            } else if (id == 2) {
                _tex = WatchUi.loadResource(Rez.Drawables.TexSnowfall) as BitmapType;
            } else if (id == 3) {
                _tex = WatchUi.loadResource(Rez.Drawables.TexBirch) as BitmapType;
            } else if (id == 4) {
                _tex = WatchUi.loadResource(Rez.Drawables.TexWindswept) as BitmapType;
            }
        }
        var tex = _tex;
        if (tex == null) {
            return;
        }
        var tints = [0x595959, 0x8C8C8C, 0xBFBFBF];
        var strength = getNumberSetting("TextureStrength", 1);
        if (strength >= 0 && strength < 3 && (dc has :drawBitmap2)) {
            dc.drawBitmap2(0, 0, tex, {:tintColor => tints[strength]});
        } else {
            dc.drawBitmap(0, 0, tex);
        }
    }

    // Slim faceted batons in the hands' metal, doubled at 12; the 3 starts outside the date.
    private function drawMarkers(dc as Dc, cx as Number, cy as Number, radius as Number,
            tones as Array<Number>) as Void {
        for (var h = 0; h < 12; h++) {
            var a = h * Math.PI / 6.0;
            if (h == 0) {
                drawBaton(dc, cx, cy, a - 0.03, radius * 0.69, radius * 0.92, radius * 0.017, tones);
                drawBaton(dc, cx, cy, a + 0.03, radius * 0.69, radius * 0.92, radius * 0.017, tones);
            } else {
                drawBaton(dc, cx, cy, a, radius * ((h == 3) ? 0.78 : 0.72), radius * 0.92, radius * 0.016, tones);
            }
        }
    }

    // One baton: two bevels split along its length, lit like the hands, with a flat polished top.
    private function drawBaton(dc as Dc, cx as Number, cy as Number, angle as Numeric,
            r0 as Numeric, r1 as Numeric, hw as Numeric, tones as Array<Number>) as Void {
        var dx = Math.sin(angle);
        var dy = -Math.cos(angle);
        var k = facetShade(angle.toFloat());
        for (var side = 1; side >= -1; side -= 2) {
            dc.setColor(mixColor(tones[1], tones[0], (side == 1) ? k : 1.0 - k), Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([
                handPt(cx, cy, dx, dy, r0, 0.0),
                handPt(cx, cy, dx, dy, r1, 0.0),
                handPt(cx, cy, dx, dy, r1, hw * side),
                handPt(cx, cy, dx, dy, r0, hw * side)
            ]);
        }
        dc.setColor(mixColor(tones[1], tones[0], 0.9), Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([
            handPt(cx, cy, dx, dy, r0, hw * 0.4),
            handPt(cx, cy, dx, dy, r1, hw * 0.4),
            handPt(cx, cy, dx, dy, r1, -hw * 0.4),
            handPt(cx, cy, dx, dy, r0, -hw * 0.4)
        ]);
    }

    // Battery power reserve, mechanical style: a quarter plate up-and-left of its pivot (between
    // 7 and 8, or between 10 and 11 when `upper`) with an engraved scale along its edge. Like a
    // real gauge the scale never changes; only the hand moves. Grooves every 5 %, long at full
    // (left) and shrinking to dots at empty (top), with brighter quarter marks. A small index marks
    // full. No numbers.
    private function drawReserve(dc as Dc, cx as Number, cy as Number, radius as Number,
            tones as Array<Number>, awake as Boolean, upper as Boolean) as Void {
        var light = tones[0];
        var dark = tones[1];
        var px = cx - radius * (upper ? 0.17 : 0.20);   // upper: 0.227R from centre, clear of BHUVI
        var py = cy + radius * (upper ? -0.15 : 0.40);
        var rs = radius * 0.28;
        var pct = System.getSystemStats().battery;

        if (awake) {   // the plate fill is left out in always-on to save lit pixels
            var plate = [[px, py]] as Array<Point2D>;
            for (var i = 0; i <= 18; i++) {
                var a = reserveAngle(i * 100.0 / 18);
                plate.add(handPt(px, py, Math.sin(a), -Math.cos(a), rs, 0.0));
            }
            dc.setColor(mixColor(0x000000, dark, 0.22), Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(plate);
        }

        dc.setPenWidth(1);
        for (var i = 0; i <= 20; i++) {   // the scale: constant, one groove every 5 %
            var q = i * 5;
            var a = reserveAngle(q);
            var gx = Math.sin(a);
            var gy = -Math.cos(a);
            dc.setColor(mixColor(dark, light, (q % 25 == 0 && q > 0) ? 0.92 : 0.68), Graphics.COLOR_TRANSPARENT);   // brighter at 25/50/75/100
            if (q == 0) {   // nothing at empty: the scale fades out at the rim's end, where the 5 % groove is already a dot
                continue;
            }
            // Each groove is a 1.1 px anti-aliased sliver at its exact length, so short grooves taper
            // in smoothly instead of snapping to whole-pixel stubs as drawLine did.
            var len = rs * 0.40 * q / 100.0 + 1.0;
            dc.fillPolygon([handPt(px, py, gx, gy, rs - len, 0.55), handPt(px, py, gx, gy, rs - 0.5, 0.55),
                handPt(px, py, gx, gy, rs - 0.5, -0.55), handPt(px, py, gx, gy, rs - len, -0.55)]);
        }
        dc.setColor(mixColor(dark, light, 0.5), Graphics.COLOR_TRANSPARENT);
        // Rim: spans the scale exactly, from full (left, 180 deg) to the 5 % groove (94.5 deg), so no
        // bare length of rim sticks out past the last groove at the empty end.
        dc.drawArc(px, py, rs + 0.5, Graphics.ARC_CLOCKWISE, 180, 94.5);

        var ia = reserveAngle(100) + 0.09;                               // index at full
        var ix = Math.sin(ia);
        var iy = -Math.cos(ia);
        dc.setColor(mixColor(dark, light, 0.85), Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([handPt(px, py, ix, iy, rs * 0.50, 1.6), handPt(px, py, ix, iy, rs * 0.70, 1.6),
            handPt(px, py, ix, iy, rs * 0.70, -1.6), handPt(px, py, ix, iy, rs * 0.50, -1.6)]);

        var ang = reserveAngle(pct);   // the only moving part: a bright, sharp needle that reaches the scale
        var hx = Math.sin(ang);
        var hy = -Math.cos(ang);
        dc.setColor(mixColor(dark, light, 0.97), Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([handPt(px, py, hx, hy, rs * 0.98, 0.0), handPt(px, py, hx, hy, rs * 0.80, radius * 0.0055),
            handPt(px, py, hx, hy, 0.0, radius * 0.012), handPt(px, py, hx, hy, 0.0, -radius * 0.012),
            handPt(px, py, hx, hy, rs * 0.80, -radius * 0.0055)]);
        dc.setColor(mixColor(dark, light, 0.85), Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(px, py, 6.5);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(px, py, 3.4);
    }

    // Moon phase at 6, classic style: two moons on a disc that turns half a revolution per lunar
    // month, seen through a semicircular window; the new moon parks behind one of two moon-sized
    // humps. Moon 0.40 x window on a 0.59 path, so the full moon clears both humps completely.
    // Waxing on the left, waning on the right. The lunar age is recomputed once an hour.
    private function drawMoon(dc as Dc, cx as Number, cy as Number, radius as Number,
            tones as Array<Number>, awake as Boolean) as Void {
        var now = Time.now().value();
        if (now / 3600 != _moonKey) {
            _moonKey = now / 3600;
            _moonAge = lunarAge(now);
        }
        var light = tones[0];
        var dark = tones[1];
        var w = radius * 0.176;   // window radius (the first design's 0.16R, +10%)
        var yb = cy + radius * 0.58;
        var rho = w * 0.59;
        var m = w * 0.40;

        if (awake) {   // sky and stars are left out in always-on to save lit pixels
            dc.setColor(0x0A1024, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(halfDisc(cx, yb, w));
            dc.setColor(mixColor(dark, light, 0.55), Graphics.COLOR_TRANSPARENT);
            var stars = [[-0.55, -0.62], [0.5, -0.72], [-0.2, -0.86], [0.76, -0.36], [-0.8, -0.3], [0.18, -0.5]];
            for (var i = 0; i < stars.size(); i++) {
                dc.fillCircle(cx + stars[i][0] * w, yb + stars[i][1] * w, 1);
            }
        }

        var al = (_moonAge - 0.5) * Math.PI;
        dc.setClip((cx - w - 2).toNumber(), (yb - w - 2).toNumber(), (2 * w + 4).toNumber(), (w + 2).toNumber());
        for (var k = 0; k < 2; k++) {   // the disc's two moons; the one below the baseline is clipped
            var a = al + k * Math.PI;
            var mx = cx + rho * Math.sin(a);
            var my = yb - rho * Math.cos(a);
            dc.setColor(mixColor(dark, light, 0.82), Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(mx, my, m - 0.5);
            dc.setColor(mixColor(dark, light, 0.95), Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(mx - m * 0.14, my - m * 0.14, m * 0.78);   // soft highlight, lit from the upper left
            dc.setColor(mixColor(dark, light, 0.7), Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(mx + m * 0.25, my + m * 0.2, m * 0.16);    // craters
            dc.fillCircle(mx - m * 0.3, my + m * 0.32, m * 0.11);
            dc.fillCircle(mx + m * 0.05, my - m * 0.35, m * 0.1);
        }
        dc.clearClip();

        dc.setPenWidth(1);
        for (var sd = -1; sd <= 1; sd += 2) {   // the humps
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(halfDisc(cx + sd * rho, yb, m + 0.8));
            dc.setColor(mixColor(dark, light, 0.62), Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx + sd * rho, yb, m + 0.8, Graphics.ARC_CLOCKWISE, 180, 0);
        }
        dc.setPenWidth(2);
        dc.setColor(mixColor(dark, light, 0.55), Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, yb, w + 1, Graphics.ARC_CLOCKWISE, 180, 0);   // the window's arch; no bottom line
    }

    // Upper half of a disc (flat side down), as a polygon.
    private function halfDisc(cx as Numeric, cy as Numeric, r as Numeric) as Array<Point2D> {
        var pts = [] as Array<Point2D>;
        for (var i = 0; i <= 20; i++) {
            var a = Math.PI * i / 20;
            pts.add([cx - r * Math.cos(a), cy - r * Math.sin(a)]);
        }
        return pts;
    }

    // Hour + minute hands. The minute hand creeps with the seconds, like a real movement.
    // All sizes are fractions of the radius, measured off the reference dial.
    private function drawHands(dc as Dc, cx as Number, cy as Number, radius as Number,
            clock as System.ClockTime, light as Number, dark as Number) as Void {
        var min = clock.min + clock.sec / 60.0;
        var hourAngle = ((clock.hour % 12) + min / 60.0) * (Math.PI / 6.0);
        drawBladeHand(dc, cx, cy, hourAngle, radius * 0.618, radius * 0.037, radius * 0.025, 0.75,
            radius * 0.217, light, dark);
        drawBladeHand(dc, cx, cy, min * (Math.PI / 30.0), radius * 0.948, radius * 0.034, radius * 0.016, 0.855,
            radius * 0.205, light, dark);
        dc.setColor(mixColor(dark, light, 0.62), Graphics.COLOR_TRANSPARENT);   // hand collet
        dc.fillCircle(cx, cy, 7);
    }

    // Sharp-edged blade hand: widest at the centre and tapering to a two-facet spear
    // point, with a flat polished top between two bevels and a short pointed tail. The
    // bevel facing the light (upper left) is bright, the other grey; they swap as it turns.
    private function drawBladeHand(dc as Dc, cx as Number, cy as Number, angle as Float,
            length as Float, hubW as Float, pointW as Float, pointFrac as Float, tail as Float,
            light as Number, dark as Number) as Void {
        var dx = Math.sin(angle);
        var dy = -Math.cos(angle);
        var k = facetShade(angle);
        var pointAt = length * pointFrac;   // where the spear point begins
        var tip = handPt(cx, cy, dx, dy, length, 0.0);
        var root = handPt(cx, cy, dx, dy, -tail, 0.0);

        for (var side = 1; side >= -1; side -= 2) {
            dc.setColor(mixColor(dark, light, (side == 1) ? k : 1.0 - k), Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([
                tip,
                handPt(cx, cy, dx, dy, pointAt, pointW * side),
                handPt(cx, cy, dx, dy, 0.0, hubW * side),
                handPt(cx, cy, dx, dy, -tail * 0.45, hubW * 0.85 * side),
                root
            ]);
        }

        // Flat polished top, 42% of the local width, stopping where the point begins.
        var start = length * 0.10;
        var startW = (hubW + (pointW - hubW) * start / pointAt) * 0.42;
        dc.setColor(mixColor(dark, light, 0.88), Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([
            handPt(cx, cy, dx, dy, start, startW),
            handPt(cx, cy, dx, dy, pointAt, pointW * 0.42),
            handPt(cx, cy, dx, dy, pointAt, -pointW * 0.42),
            handPt(cx, cy, dx, dy, start, -startW)
        ]);

        // Ridge down the point.
        var ridge = handPt(cx, cy, dx, dy, pointAt, 0.0);
        dc.setColor(mixColor(0x000000, dark, 0.65), Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawLine(ridge[0], ridge[1], tip[0], tip[1]);
    }

    // Thin needle with a broad faceted counterweight, in the hands' metal.
    private function drawSecondsHand(dc as Dc, cx as Number, cy as Number, radius as Number,
            angle as Float, light as Number, dark as Number) as Void {
        var dx = Math.sin(angle);
        var dy = -Math.cos(angle);
        var len = radius * 0.972;
        var tail = radius * 0.347;
        var w = radius * 0.025;
        var k = facetShade(angle);

        dc.setColor(mixColor(dark, light, 0.5), Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([
            handPt(cx, cy, dx, dy, len, radius * 0.006),
            handPt(cx, cy, dx, dy, len, -radius * 0.006),
            handPt(cx, cy, dx, dy, 0.0, -radius * 0.0095),
            handPt(cx, cy, dx, dy, 0.0, radius * 0.0095)
        ]);
        for (var side = 1; side >= -1; side -= 2) {
            dc.setColor(mixColor(dark, light, (side == 1) ? k : 1.0 - k), Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([
                handPt(cx, cy, dx, dy, 0.0, 0.0),
                handPt(cx, cy, dx, dy, 0.0, w * 0.5 * side),
                handPt(cx, cy, dx, dy, -radius * 0.08, w * side),
                handPt(cx, cy, dx, dy, -tail * 0.92, w * side),
                handPt(cx, cy, dx, dy, -tail, 0.0)
            ]);
        }
    }

    // Point t along the hand from the centre and w across it (positive = clockwise side).
    private function handPt(cx as Numeric, cy as Numeric, dx as Numeric, dy as Numeric,
            t as Numeric, w as Numeric) as Point2D {
        return [cx + t * dx - w * dy, cy + t * dy + w * dx];
    }

    // ---------------------------------------------------------------- HELPERS

    private function resolveAccent(idx as Number) as Number {
        switch (idx) {
            case 1:  return Graphics.COLOR_BLUE;
            case 2:  return Graphics.COLOR_GREEN;
            case 3:  return Graphics.COLOR_ORANGE;
            case 4:  return Graphics.COLOR_RED;
            default: return Graphics.COLOR_WHITE;
        }
    }

    // [light facet, dark facet] per Hand Color: 0 Ivory, 1 Gold, 2 White, 3 Rose Gold, 4 Silver.
    private function handTones(idx as Number) as Array<Number> {
        switch (idx) {
            case 0:  return [0xF4EEDF, 0x8C846F];
            case 1:  return [0xF5DD96, 0x8F6C27];
            case 2:  return [0xFFFFFF, 0x9A9DA3];
            case 3:  return [0xF2C6B8, 0x8A5246];
            default: return [0xF3F4F5, 0x7D8085];   // neutral steel
        }
    }

    private function getNumberSetting(key as String, def as Number) as Number {
        var v = Application.Properties.getValue(key);
        if (v instanceof Lang.Number) { return v; }
        return def;
    }

    private function getBoolSetting(key as String, def as Boolean) as Boolean {
        var v = Application.Properties.getValue(key);
        if (v instanceof Lang.Boolean) { return v; }
        return def;
    }

    private function getStringSetting(key as String, def as String) as String {
        var v = Application.Properties.getValue(key);
        if (v instanceof Lang.String && (v as String).length() > 0) { return v; }
        return def;
    }
}
