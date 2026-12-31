.pragma library
// One preset per id returned by scripts/holidays.py. This file is only the look and the jokes.
//   accent   tints the Material surfaces        colors   particle colours
//   glyphs   Nerd Font code points ([] = paper confetti)
//   motion   "fall" | "confetti"       charm    the ornament drawn by HolidayMascot.qml
function p(id, label, name, accent, colors, glyphs, motion, charm, lines) {
    return { id: id, label: label, name: name, accent: accent, colors: colors,
             glyphs: glyphs, motion: motion, charm: charm, lines: lines }
}
var list = [
    p("christmas", "Christmas", "Merry Christmas", "#5fbf77", ["#ffffff", "#d8ecff", "#bfe0ff"], [0xF2DC], "fall", "bell",
      ["Ding! Season's greetings.", "Let it snow.", "Warm cocoa weather."]),
    p("newyear", "New Year", "Happy New Year", "#ffd166", ["#ffd166", "#ff6b8b", "#6ea8ff", "#7bd88f", "#b79cff"], [], "confetti", "firework",
      ["Here's to a bright year.", "New page, fresh start."]),
    p("republic", "Republic Day", "Happy Republic Day", "#ff9933", ["#ff9933", "#ffffff", "#3fae5a"], [], "confetti", "flag",
      ["Jai Hind!"]),
    p("valentine", "Valentine's", "Happy Valentine's Day", "#ff6b8b", ["#ff6b8b", "#ff97ab", "#ff4d6d"], [0xF004], "fall", "heart",
      ["Sent with love."]),
    p("independence", "Independence Day", "Happy Independence Day", "#ff9933", ["#ff9933", "#ffffff", "#3fae5a"], [], "confetti", "flag",
      ["Jai Hind!"]),
    p("halloween", "Halloween", "Happy Halloween", "#ff8c42", ["#ff8c42", "#b79cff", "#e8e8f0"], [0xF02A0], "fall", "pumpkin",
      ["Boo!", "Spooky season."]),
    p("lunar", "Lunar New Year", "Happy Lunar New Year", "#ff5a4f", ["#ff5a4f", "#ffd166"], [0xF005], "fall", "lantern",
      ["Good fortune to you."]),
    p("eidfitr", "Eid al-Fitr", "Eid Mubarak", "#7bd88f", ["#7bd88f", "#ffe29a", "#ffffff"], [0xF186, 0xF005], "fall", "crescent",
      ["Joy and good food to you."]),
    p("holi", "Holi", "Happy Holi", "#ff5ec4", ["#ff5ec4", "#ffd23f", "#4dd8ff", "#7bd88f", "#a98bff"], [0xF111], "confetti", "splash",
      ["Bura na mano, Holi hai!"]),
    p("easter", "Easter", "Happy Easter", "#b79cff", ["#b79cff", "#ffd6e8", "#c8f7c5"], [0xF024A], "fall", "egg",
      ["A bright spring day."]),
    p("vishu", "Vishu", "Happy Vishu", "#ffd23f", ["#ffd23f", "#ffe680", "#f5b700"], [0xF024A], "fall", "konna",
      ["A golden start to the year."]),
    p("eidadha", "Eid al-Adha", "Eid Mubarak", "#7bd88f", ["#7bd88f", "#ffe29a", "#ffffff"], [0xF186, 0xF005], "fall", "crescent",
      ["Share the feast."]),
    p("onam", "Onam", "Happy Onam", "#ffb000", ["#ffb000", "#ff6b35", "#ffffff", "#c2185b", "#7bd88f"], [0xF024A], "fall", "pookalam",
      ["Happy sadya!"]),
    p("diwali", "Diwali", "Happy Diwali", "#ffab40", ["#ffab40", "#ffd166", "#ff7043"], [0xF06D, 0xF005], "fall", "diya",
      ["May your lights shine."]),
    p("hanukkah", "Hanukkah", "Happy Hanukkah", "#6ea8ff", ["#6ea8ff", "#ffffff", "#ffd166"], [0xF005], "fall", "menorah",
      ["Light and latkes."])
]
