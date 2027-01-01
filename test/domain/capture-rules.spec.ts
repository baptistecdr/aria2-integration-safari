import { describe, expect, it } from "vitest";
import { extractLinks, isTorrent, isTorrentLike } from "@/domain/capture-rules";

describe("isTorrentLike", () => {
  it.each([
    "https://example.com/file.torrent",
    "file.meta4",
    "https://example.com/file.metalink",
    "https://example.com/file.torrent?token=abc",
    "https://example.com/file.torrent#top",
    "https://example.com/FILE.TORRENT",
    "https://example.com/download.php?file=file.torrent",
    "C# course.torrent",
  ])("recognizes %s", (name) => {
    expect(isTorrentLike(name)).toBe(true);
  });

  it.each(["https://example.com/file.zip", "file.torrent.zip", "https://example.com/file.zip?v=1", "magnet:?xt=urn:btih:abc&dn=file.torrent", "", undefined])(
    "does not recognize %s",
    (name) => {
      expect(isTorrentLike(name)).toBe(false);
    },
  );
});

describe("isTorrent", () => {
  it.each(["file.torrent", "FILE.TORRENT", "https://example.com/file.torrent?token=abc"])("recognizes %s", (name) => {
    expect(isTorrent(name)).toBe(true);
  });

  it.each(["file.meta4", "https://example.com/file.metalink?token=abc", undefined])("does not recognize %s", (name) => {
    expect(isTorrent(name)).toBe(false);
  });
});

describe("extractLinks", () => {
  it.each([
    { text: "Get https://a.com/1.zip and\nftp://b.com/2 now", links: ["https://a.com/1.zip", "ftp://b.com/2"] },
    { text: "magnet:?xt=urn:btih:abc&dn=file sftp://c.com/3", links: ["magnet:?xt=urn:btih:abc&dn=file", "sftp://c.com/3"] },
    {
      text: "See https://a.com/1.zip, (https://a.com/2.zip) or <https://a.com/3.zip>.",
      links: ["https://a.com/1.zip", "https://a.com/2.zip", "https://a.com/3.zip"],
    },
    { text: "https://a.com/file_(1)", links: ["https://a.com/file_(1)"] },
    { text: "no link here: example, mailto:me@a.com", links: [] },
    { text: "", links: [] },
  ])("finds $links in '$text'", ({ text, links }) => {
    expect(extractLinks(text)).toEqual(links);
  });
});
