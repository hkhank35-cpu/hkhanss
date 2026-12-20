#!/bin/bash
# Simulator check: the app must start, stay alive on every screen, and its screens are saved as pictures.
set -u
APP=$1; ID=com.hkhaanns.ios; OUT=ekran; mkdir -p $OUT
DEV=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
l=[x['udid'] for k in sorted(d) if 'iOS' in k for x in d[k] if x['name'].startswith('iPhone')]
big=[x['udid'] for k in sorted(d) if 'iOS' in k for x in d[k] if 'Pro Max' in x['name']]
print((big or l)[-1])")
xcrun simctl boot "$DEV"; xcrun simctl bootstatus "$DEV" > /dev/null
xcrun simctl install "$DEV" "$APP" || exit 1
DATA="$(xcrun simctl get_app_container "$DEV" $ID data)/Library/Application Support/HKHAANNS"
BAD=""
shot() { # name, seconds, launch arguments
  local n=$1 s=$2; shift 2
  xcrun simctl terminate "$DEV" $ID 2>/dev/null
  xcrun simctl launch "$DEV" $ID "$@" || BAD="$BAD $n(acilmadi)"
  sleep "$s"
  xcrun simctl io "$DEV" screenshot --type=jpeg "$OUT/$n.jpg"
  xcrun simctl spawn "$DEV" launchctl list | grep -q "$ID" || BAD="$BAD $n(coktu)"
}
shot 00-bos-acilis 9
xcrun simctl terminate "$DEV" $ID
python3 tools/smoke_seed.py "$DATA" --eski
shot 01-eski-kayit 12 -hkTab 0
xcrun simctl terminate "$DEV" $ID
python3 tools/smoke_seed.py "$DATA"
shot 02-giris 25 -hkTab 0
H=clock,continue,new_episodes,top10_movies,top10_series,platforms,live_sport,pop_movies,pop_series,recent,favorites,discover,stats
shot 03-giris-oneri 14 -hkTab 0 -homeHidden $H,watchlist,rec_genres
shot 03b-giris-turler 10 -hkTab 0 -homeHidden $H,rec_movies,rec_series
shot 04-tv 6 -hkTab 1
shot 05-film-imdb 14 -hkTab 2 -hkSort 1
shot 06-film-2019 8 -hkTab 2 -hkSort 3 -hkYear 2019
shot 07-dizi 8 -hkTab 3 -hkSort 1
shot 08-izleme-listem 8 -hkTab 0 -hkOpen watchlist
shot 09-detay 10 -hkTab 0 -hkOpen detail
cp ~/Library/Logs/DiagnosticReports/HKHAANNS*.ips $OUT/ 2>/dev/null
cp "$DATA/imdb_titles.json" $OUT/ 2>/dev/null
echo "Sorunlu:${BAD:- yok}"; echo "${BAD:-yok}" > $OUT/sonuc.txt
[ -z "$BAD" ] || { echo "::error title=Simulator::$BAD"; exit 1; }
