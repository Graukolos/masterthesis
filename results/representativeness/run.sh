#!/bin/bash

set -uo pipefail

ROOT=/root/crt
C=$ROOT/custom-networks
CRT=$ROOT/target/release/crt
DCG=$ROOT/Dataflow_Code_Generator/build/Dataflow_Code_Generator
W=/root/repr
CORES=$(nproc)
CONFIGS="single threads rayon tokio dcg"
JOBS=${JOBS:-6}

DF=$C/DigitalFilters
NETS=(
	"fft_leveled|$C/FFT/src/fft_leveled.xdf|$C/FFT/src|$C/FFT/lib/native/sinks_64|"
	"fft|$C/FFT/src/fft.xdf|$C/FFT/src|$C/FFT/lib/native/sinks_64|"
	"fft_16|$C/FFT/src/fft_16.xdf|$C/FFT/src|$C/FFT/lib/native/sinks_16|"
	"fft_8|$C/FFT/src/fft_8.xdf|$C/FFT/src|$C/FFT/lib/native/sinks_8|"
	"lms_low|$DF/src/LMS/LMS_lowlevel.xdf|$DF/src|$DF/lib/native|lms"
	"dynroute|$C/dynroute/src/dynroute.xdf|$C/dynroute/src|$C/dynroute/lib/native|"
	"fir_mono|$DF/src/FIR/FIR_monolithic.xdf|$DF/src|$DF/lib/native|fir|fir"
	"fir_mono_sf|$DF/src/FIR/FIR_monolithic_sf.xdf|$DF/src|$DF/lib/native|fir|fir_sf"
	"iir_mono|$DF/src/IIR/IIR_monolithic.xdf|$DF/src|$DF/lib/native|iir|iir"
	"iir_mono_sf|$DF/src/IIR/IIR_monolithic_sf.xdf|$DF/src|$DF/lib/native|iir_sf|iir_sf"
	"lms_mono|$DF/src/LMS/LMS_monolithic.xdf|$DF/src|$DF/lib/native|lms|lms"
)

lookup() {
	local entry
	for entry in "${NETS[@]}"; do
		IFS='|' read -r name xdf src nat inputs ref <<<"$entry"
		[ "$name" = "$1" ] && return 0
	done
	return 1
}

build() {
	local net=$1 config=$2 out
	lookup "$net"
	out=$W/build/$net/$config
	[ -x "$out/prog" ] && return 0
	rm -rf "$out"
	mkdir -p "$out"
	local start=$SECONDS
	if [ "$config" = dcg ]; then
		{
			"$DCG" -d "$src" -n "$xdf" -w "$out" -s 1024 -c "$CORES" --opt_sched --silent &&
				for c in "$nat"/*.c; do
					gcc -O3 -std=gnu11 -x c -I"$out" -c "$c" -o "$out/$(basename "$c").o" || exit 1
				done &&
				g++ -O3 -std=c++11 -Wno-narrowing -I. -c "$out/main.cpp" -o "$out/main.o" &&
				g++ -O3 -std=c++11 "$out"/*.o -o "$out/prog" -lpthread
		} >"$out.log" 2>&1
	else
		{
			"$CRT" "$xdf" "$src" --out "$out/gen" --backend "$config" --cap 1024 \
				--fire-budget 1024 --native-dir "$nat" &&
				CARGO_TARGET_DIR=$out/target cargo build --release --quiet \
					--manifest-path "$out/gen/Cargo.toml" &&
				pkg=$(sed -n 's/^name = "\(.*\)"$/\1/p' "$out/gen/Cargo.toml" | head -n1) &&
				cp "$out/target/release/$pkg" "$out/prog" &&
				rm -rf "$out/target"
		} >"$out.log" 2>&1
	fi
	if [ -x "$out/prog" ]; then
		echo "built $net $config in $((SECONDS - start))s"
	else
		echo "FAILED $net $config, see $out.log"
	fi
}

prepare() {
	local net=$1 dir=$W/run/$1
	lookup "$net"
	mkdir -p "$dir"
	[ -n "$inputs" ] && cp "$DF/lib/input_signals/$inputs"/*.in "$dir/"
	return 0
}

check() {
	local net=$1 config=$2 dir=$W/run/$1 r rc n
	lookup "$net"
	cd "$dir" || return 1
	rm -f sink.out
	timeout 300 "$W/build/$net/$config/prog" >/dev/null 2>&1
	rc=$?
	r="rc=$rc"
	if [ $rc -eq 0 ] && [ -n "$ref" ]; then
		n=$(wc -l <"$DF/lib/reference_output/$ref/sink.out")
		if head -n "$n" sink.out | cmp -s - "$DF/lib/reference_output/$ref/sink.out"; then
			r="$r ref=match"
		else
			r="$r ref=MISMATCH"
		fi
	fi
	echo "check $net $config $r"
	[ $rc -eq 0 ]
}

measure() {
	local net=$1 runs=10 warmup=1 args=() config
	lookup "$net"
	if [ "$net" = lms_low ]; then
		runs=3
		warmup=0
	fi
	for config in $CONFIGS; do
		if check "$net" "$config"; then
			args+=(-n "$config" "$W/build/$net/$config/prog")
		fi
	done
	cd "$W/run/$net" || return
	mkdir -p "$W/results"
	hyperfine --warmup "$warmup" --runs "$runs" -N --style none \
		--export-json "$W/results/$net.json" "${args[@]}" >/dev/null 2>&1
	python3 -c "
import json
rs = json.load(open('$W/results/$net.json'))['results']
t = {r['command']: r['mean'] for r in rs}
print('result $net ' + ' '.join(f\"{c}={t[c] * 1000:.1f}ms\" for c in t))"
}

export -f build lookup
export ROOT C CRT DCG W CORES DF
export NETS_STR=$(printf '%s\n' "${NETS[@]}")

case ${1:-all} in
build | all)
	echo "== build $(date +%T)"
	for entry in "${NETS[@]}"; do
		IFS='|' read -r name _ <<<"$entry"
		for config in $CONFIGS; do echo "$name $config"; done
	done | xargs -P "$JOBS" -L 1 bash -c 'NETS=(); while IFS= read -r l; do NETS+=("$l"); done <<<"$NETS_STR"; build "$0" "$1"'
	;;&
measure | all)
	echo "== measure $(date +%T)"
	for entry in "${NETS[@]}"; do
		IFS='|' read -r name _ <<<"$entry"
		prepare "$name"
		measure "$name"
	done
	;;&
anchor | all)
	echo "== anchor $(date +%T)"
	cd "$ROOT" && MACHINE=ryzen OUT=$W/anchor WORK=$W/anchor-work experiments/bench.sh baseline
	;;
esac
echo "== done $(date +%T)"
