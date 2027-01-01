const TORRENT = /\.torrent$/i;
const METALINK = /\.(meta4|metalink)$/i;

function hasExtension(urlOrFilename: string | undefined, extension: RegExp): boolean {
  // A magnet link is not a file to fetch, even when the name it carries ends with .torrent.
  if (urlOrFilename === undefined || /^magnet:/i.test(urlOrFilename)) {
    return false;
  }
  if (extension.test(urlOrFilename)) {
    return true;
  }
  // In a URL, the extension may be followed by a query or a fragment. In a filename, "?" and "#" are ordinary characters.
  return urlOrFilename.includes("://") && extension.test(urlOrFilename.replace(/[?#].*$/, ""));
}

export function isTorrent(urlOrFilename: string | undefined): boolean {
  return hasExtension(urlOrFilename, TORRENT);
}

// Whether aria2 should add the file as a torrent or a metalink instead of downloading it.
export function isTorrentLike(urlOrFilename: string | undefined): boolean {
  return isTorrent(urlOrFilename) || hasExtension(urlOrFilename, METALINK);
}

// The links aria2 can download, up to the next space, quote or angle bracket.
const LINKS = /\b(?:(?:https?|s?ftp):\/\/|magnet:\?)[^\s<>"]+/gi;

// Returns the links found in a text, without the punctuation of the sentence around them.
export function extractLinks(text: string): string[] {
  return (text.match(LINKS) ?? []).map((link) =>
    // A closing parenthesis belongs to the link only when the link also has an opening one.
    link.replace(link.includes("(") ? /[.,;:!?'»\]]+$/ : /[.,;:!?'»\])]+$/, ""),
  );
}
