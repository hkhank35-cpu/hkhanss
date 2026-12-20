"""Made-up list for the simulator check (CI only): public film names, no working streams."""
import json, sys, os
out = sys.argv[1]
os.makedirs(out, exist_ok=True)
def ch(name, kind, group, tt="", rating=0.0, added=0, url=None, key="", s=0, e=0):
    return dict(name=name, url=url or f"http://127.0.0.1/{kind}/{abs(hash(name)) % 10**9}-{s}-{e}.mp4",
                logo=f"https://images.metahub.space/poster/small/{tt}/img" if tt else "", group=group, kind=kind, userAgent="", referrer="",
                rating=rating, plot="", genre="", added=added, seriesKey=key, season=s, episode=e, sourceId="deneme")
films = [("TR: Esaretin Bedeli (1994) [Dublaj]", "tt0111161", "Dram", 8.7), ("Kara Şövalye | 2008 | TR Dublaj", "tt0468569", "Aksiyon", 8.5),
  ("Blade Runner 2049 | 2017 | TR Subtitles", "tt1856101", "Bilim Kurgu", 0), ("1917 | 2019 | 4K", "tt8579674", "Savaş", 0), ("Joker (2019)", "tt7286456", "Dram", 8.1),
  ("Parazit (2019)", "tt6751668", "Gerilim", 8.5), ("Başlangıç (2010)", "tt1375666", "Bilim Kurgu", 8.4), ("Gladyatör (2000)", "tt0172495", "Aksiyon", 8.2),
  ("Matrix (1999)", "tt0133093", "Aksiyon", 8.2), ("John Wick (2014)", "tt2911666", "Aksiyon", 7.4), ("Mad Max: Fury Road (2015)", "tt1392190", "Aksiyon", 7.6),
  ("Yıldızlararası (2014)", "tt0816692", "Bilim Kurgu", 8.4), ("Baba (1972)", "tt0068646", "Suç", 8.7), ("Yedi (1995)", "tt0114369", "Gerilim", 8.4),
  ("Dune (2021)", "tt1160419", "Bilim Kurgu", 7.8), ("Oppenheimer (2023)", "tt15398776", "Dram", 8.1), ("Ölümcül Deney (2002)", "tt0120804", "Korku", 6.6)]
shows = [("Breaking Bad", "tt0903747", "Suç Dizileri", 8.9), ("Chernobyl", "tt7366338", "Dram Dizileri", 8.7), ("Game of Thrones", "tt0944947", "Fantastik Diziler", 8.4), ("Dark", "tt5753856", "Bilim Kurgu Dizileri", 0)]
c = [ch(f"Deneme Kanal {i}", "live", "Ulusal" if i < 6 else "Spor") for i in range(1, 12)]
c += [ch(n, "movie", g, tt, r, 1_700_000_000 + i * 9000) for i, (n, tt, g, r) in enumerate(films)]
for n, tt, g, r in shows:
    c.append(ch(n, "series", g, tt, r, 1_700_000_000, url=f"m3useries:deneme:{n}", key=n))
    c += [ch(f"{n} S01E0{e}", "series", g, tt, r, 0, key=n, s=1, e=e) for e in (1, 2, 3)]
by = {x["name"]: x for x in c}
rec = lambda n, at: dict(channel=by[n], at=at)
state = dict(playlists=[dict(id="deneme", name="Deneme", type="m3u", url="http://127.0.0.1/liste.m3u", server="", user="", **{"pass": ""})],
             favorites=[], recents=[rec("Matrix (1999)", 800000000.0), rec("John Wick (2014)", 799990000.0)], progress={by["Matrix (1999)"]["url"]: 1200.0})
if "--eski" not in sys.argv:  # an old state file has no watchlist field
    state["watchlist"] = [rec("Dune (2021)", 800000000.0), rec("Dark", 799999000.0)]
json.dump(c, open(os.path.join(out, "channels.json"), "w"))
json.dump(state, open(os.path.join(out, "state.json"), "w"))
