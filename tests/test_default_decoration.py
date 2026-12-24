# SPDX-License-Identifier: MIT
import pathlib, unittest
ROOT = pathlib.Path(__file__).resolve().parent.parent
class DefaultDecoration(unittest.TestCase):
    def test_dotted_is_default_everywhere(self):
        for rel in ["theme/install.sh","scripts/install-release.sh","theme/kwin/kwinrc.koollook",
                    "theme/look-and-feel/org.koollook.desktop/contents/defaults",
                    "theme/look-and-feel/org.koollook.light.desktop/contents/defaults"]:
            text=(ROOT/rel).read_text()
            self.assertIn("__aurorae__svg__KoollookDotted",text,rel)
            self.assertNotIn("__aurorae__svg__Koollook'",text,rel)
            self.assertNotIn("theme=__aurorae__svg__Koollook\n",text,rel)
if __name__=="__main__": unittest.main()
