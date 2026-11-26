#!/bin/sh
# Wallhaven widget: a command widget that prints a JSON layout (PROVIDERS.md,
# "Layouts"), a grid of thumbnails, each opening its wallhaven.cc page.
# Its settings arrive as W_SORTING, W_COUNT, W_COLUMNS and W_SKETCHY.
# Public API, no key: general, anime and people categories.

case ${W_SORTING:-hot} in
  latest)  query="sorting=date_added";   title="Latest" ;;
  toplist) query="sorting=toplist&topRange=1w"; title="Top this week" ;;
  random)  query="sorting=random";        title="Random" ;;
  *)       query="sorting=hot";           title="Hottest" ;;
esac
[ "${W_SKETCHY:-false}" = true ] && purity=110 || purity=100

curl -fsS --max-time 12 --max-filesize 1048576 \
  "https://wallhaven.cc/api/v1/search?$query&purity=$purity&categories=111" 2>/dev/null |
jq -c --arg title "Wallhaven · $title" --argjson n "${W_COUNT:-6}" --argjson cols "${W_COLUMNS:-3}" '
  { title: $title, layout: "grid", columns: $cols, gap: 6,
    items: [ (.data // [])[: $n][] | { type: "image", src: .thumbs.small, open: .url, ratio: 1.5, radius: 6 } ] }
' || printf '{"title":"Wallhaven","items":[{"type":"text","value":"wallhaven.cc didn'"'"'t answer","tone":"dim"}]}\n'
