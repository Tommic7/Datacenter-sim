#!/bin/sh
# Runs every play on a computer and on a phone, upright and sideways:  tools/plays.sh [name…]
cd "$(dirname "$0")/.." || exit 1
bad=0
for f in ${*:-$(ls plays/*.gd | xargs -n1 basename -s .gd | grep -v '^play$\|^run$')}; do
	for shape in computer phone sideways; do
		out=$(tools/play.sh "$f" $shape 2>&1) && fine=1 || { fine=0; bad=1; }
		echo "$out" | grep "checks," | sed "s/:/ on $shape:/"
		[ $fine = 1 ] || echo "$out" | grep -A3 'WRONG\|SCRIPT ERROR' | cut -c1-180 | head -12
	done
done
exit $bad
