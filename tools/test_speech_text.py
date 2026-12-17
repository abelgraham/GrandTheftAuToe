import unittest

from tools.aaron_voice import speech_text


class SpeechTests(unittest.TestCase):
    def test_controls(self):
        for subtitle, expected in [
            ("Call me (J) when you're ready.", "Call me when you're ready."),
            ("[T] Toss it (E)!", "Toss it!"),
            ("Come in (E at his door).", "Come in."),
            ("Hey (it's me), Oz! [laughs]", "Hey (it's me), Oz! [laughs]"),
        ]:
            line = {"text": subtitle}
            self.assertEqual(speech_text(line), expected)
            self.assertEqual(line["text"], subtitle)

    def test_override(self):
        self.assertEqual(speech_text({"text": "Call (J)", "spoken_text": "Hey [Tab]!"}), "Hey!")

    def test_empty(self):
        with self.assertRaises(SystemExit):
            speech_text({"text": "[E]"})
