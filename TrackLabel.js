// Normalise MPRIS metadata into a single "Artist - Track" label.
// Generic: no player- or app-specific logic, so any MPRIS source works.
var MAX_LABEL_LENGTH = 300

// Promotional tags commonly appended to YouTube video titles. Requiring
// "official" for the short video/audio forms avoids stripping meaningful
// words from ordinary track titles coming from music players.
var PROMO_TAG = /\s*\((?:official\s+(?:music\s+)?(?:video|audio|lyric\s+video|lyrics?|visualizer|performance|live)|(?:lyric\s+video|lyrics?|with\s+lyrics|music\s+video|visualizer))\)/gi
var TOPIC_SUFFIX = /\s*-\s*topic\s*$/i
var CONTROL_CHARS = /[\u0000-\u001f\u007f]/g
var WHITESPACE = /\s+/g

function clean(value) {
  return String(value === undefined || value === null ? "" : value)
    .replace(CONTROL_CHARS, " ")
    .replace(WHITESPACE, " ")
    .trim()
}

function cleanArtist(value) {
  return clean(value).replace(TOPIC_SUFFIX, "").trim()
}

function stripPromoTags(value) {
  return clean(clean(value).replace(PROMO_TAG, ""))
}

function escapeRegExp(value) {
  return value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
}

function stripArtistPrefix(title, artist) {
  if (!artist || !title) return title
  var prefix = new RegExp("^" + escapeRegExp(artist) + "\\s*(?:[-:\\u2013\\u2014]|/)\\s+", "i")
  if (!prefix.test(title)) return title
  return clean(title.substring(artist.length).replace(/^\s*(?:[-:\u2013\u2014]|\/)\s+/, ""))
}

function label(artistRaw, titleRaw) {
  var artist = cleanArtist(artistRaw)
  var title = stripPromoTags(titleRaw)
  title = stripPromoTags(stripArtistPrefix(title, artist))

  var result = artist && title ? artist + " - " + title : (artist || title)
  if (result.length > MAX_LABEL_LENGTH)
    result = result.substring(0, MAX_LABEL_LENGTH - 1).trim() + "\u2026"
  return result
}

if (typeof module !== "undefined") {
  module.exports = {
    label: label,
    cleanArtist: cleanArtist,
    stripPromoTags: stripPromoTags,
    MAX_LABEL_LENGTH: MAX_LABEL_LENGTH
  }
}
