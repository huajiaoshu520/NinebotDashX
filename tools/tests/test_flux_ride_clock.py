import unittest

from tools.flux_ride_clock import UnsupportedWallClock, transform_ride_clock


def theme(body: str, telemetry: str = "_ s: TelemetrySnapshot") -> str:
    return f"func drawTheme(_ canvas: DashCanvas, {telemetry}) {{\n{body}\n}}\n"


class FluxRideClockTest(unittest.TestCase):
    def test_converts_clock_drawn_as_text_without_changing_animation_or_label(self):
        source = theme("""
    let phase = snapshotClockSec(s)
    canvas.drawText(text: "TIME", x: 120)
    canvas.drawText(text: Date().formatted(date: .omitted, time: .shortened), x: 120)
""")
        expected = source.replace("Date().formatted(date: .omitted, time: .shortened)", "snapshotClockText(s)")
        self.assertEqual(transform_ride_clock(source), expected)
        self.assertEqual(transform_ride_clock(expected), expected)

    def test_converts_telemetry_timestamp_at_a_gradient_label(self):
        source = theme("""
    canvas.drawGradientText(text: ctx.s.timestamp.formatted(.dateTime.hour().minute()), x: 120)
""", "_ ctx: DashThemeContext")
        self.assertEqual(
            transform_ride_clock(source),
            source.replace("ctx.s.timestamp.formatted(.dateTime.hour().minute())", "snapshotClockText(ctx.s)"),
        )

    def test_removes_local_formatter_used_only_for_clock_display(self):
        formatter = '    let f = DateFormatter()\n    f.dateFormat = "HH:mm"\n'
        source = theme(formatter + """    let time: String = f.string(from: Date())
    canvas.drawText(text: time, x: 120)
    canvas.drawGradientText(text: time, x: 140)""")
        self.assertEqual(
            transform_ride_clock(source),
            source.replace(formatter, "").replace("f.string(from: Date())", "snapshotClockText(s)"),
        )

    def test_skips_comments_and_string_literals(self):
        source = theme(r'''
    // Date().formatted(date: .omitted, time: .shortened)
    /* nested /* DateFormatter() */ Calendar.current */
    canvas.drawText(text: "Date() \"Calendar\" \(snapshotClockText(s))", x: 120)
    canvas.drawText(text: #"DateFormatter() "(quoted)" "#, x: 120)
''')
        self.assertEqual(transform_ride_clock(source), source)

    def test_requires_an_unambiguous_clock_display(self):
        samples = [
            theme("let timing = Date().timeIntervalSinceReferenceDate"),
            theme("canvas.drawText(text: Date().formatted(), x: 120)"),
            theme("logger.drawText(text: Date().formatted(date: .omitted, time: .shortened), x: 120)"),
            theme("canvas.drawText(text: Date().formatted(date: .omitted, time: .standard), x: 120)", "_ time: Double"),
            theme("""let time = Date().formatted(date: .omitted, time: .shortened)
    canvas.drawText(text: time, x: 120)
    updateAnimation(from: time)"""),
            theme("""let f = DateFormatter()
    f.dateFormat = "M/d/yy"
    canvas.drawText(text: f.string(from: Date()), x: 120)"""),
            theme("""let f = DateFormatter()
    f.dateFormat = "HH:mm"
    updateFormatter(f)
    canvas.drawText(text: f.string(from: Date()), x: 120)"""),
            theme(r'''canvas.drawText(text: "\(Date().formatted(date: .omitted, time: .standard))", x: 120)'''),
            theme(r'''canvas.drawText(text: """
    Time: \(
        Date().formatted(date: .omitted, time: .standard)
    )
    """, x: 120)'''),
        ]
        for source in samples:
            with self.subTest(source=source), self.assertRaises(UnsupportedWallClock):
                transform_ride_clock(source)


if __name__ == "__main__":
    unittest.main()
