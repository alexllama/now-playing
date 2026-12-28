const assert = require("node:assert/strict")
const { describe, it } = require("node:test")
const TrackLabel = require("../TrackLabel.js")

describe("TrackLabel.label", () => {
  it("formats Artist - Track", () => {
    assert.equal(TrackLabel.label("Coltaine", "Keep Me Down in the Deep"), "Coltaine - Keep Me Down in the Deep")
  })

  it("removes a duplicate artist prefix from the title", () => {
    assert.equal(
      TrackLabel.label("Coltaine", "Coltaine - Keep Me Down in the Deep (Official Video)"),
      "Coltaine - Keep Me Down in the Deep"
    )
  })

  it("handles case differences, en/em dashes, and colon separators", () => {
    assert.equal(TrackLabel.label("Daft Punk", "daft punk – One More Time"), "Daft Punk - One More Time")
    assert.equal(TrackLabel.label("Daft Punk", "Daft Punk: One More Time"), "Daft Punk - One More Time")
  })

  it("strips official video and other promo tags, including stacked ones", () => {
    assert.equal(TrackLabel.label("Coltaine", "Song (Official Video)"), "Coltaine - Song")
    assert.equal(TrackLabel.label("Coltaine", "Song (Official Music Video)"), "Coltaine - Song")
    assert.equal(TrackLabel.label("Coltaine", "Song (Official Audio)"), "Coltaine - Song")
    assert.equal(TrackLabel.label("Coltaine", "Song (Official Lyric Video)"), "Coltaine - Song")
    assert.equal(TrackLabel.label("Coltaine", "Song (Lyrics)"), "Coltaine - Song")
    assert.equal(TrackLabel.label("Coltaine", "Song (Official Video) (4K) (Official Audio)"), "Coltaine - Song (4K)")
  })

  it("keeps meaningful parenthesised parts of titles", () => {
    assert.equal(TrackLabel.label("Artist", "Song (Live at Wembley)"), "Artist - Song (Live at Wembley)")
    assert.equal(TrackLabel.label("Artist", "Song (Remastered 2024)"), "Artist - Song (Remastered 2024)")
  })

  it("strips YouTube Music's - Topic suffix from artist", () => {
    assert.equal(TrackLabel.label("Coltaine - Topic", "Coltaine - Keep Me Down (Official Video)"), "Coltaine - Keep Me Down")
  })

  it("handles missing artist or title", () => {
    assert.equal(TrackLabel.label("", "Song (Official Video)"), "Song")
    assert.equal(TrackLabel.label("Artist", ""), "Artist")
    assert.equal(TrackLabel.label(null, undefined), "")
  })

  it("collapses whitespace and strips control characters", () => {
    assert.equal(TrackLabel.label("  Artist \n - Topic ", "Artist  -\t Song  (Official Video)"), "Artist - Song")
    assert.equal(TrackLabel.label("A\u0000B", "C\u0007D"), "A B - C D")
  })

  it("neutralises markup-shaped input and caps length", () => {
    const evil = '<img src="https://example.invalid/tracker">'
    assert.equal(TrackLabel.label(evil, "Song"), evil + " - Song")
    const long = "A".repeat(1000)
    assert.equal(TrackLabel.label("Artist", long).length, TrackLabel.MAX_LABEL_LENGTH)
    assert.ok(TrackLabel.label("Artist", long).endsWith("…"))
  })

  it("does not break on regex metacharacters in artist names", () => {
    assert.equal(TrackLabel.label("AC/DC (Live)", "AC/DC (Live) - Thunderstruck"), "AC/DC (Live) - Thunderstruck")
  })
})
