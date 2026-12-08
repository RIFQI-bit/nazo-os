#!/usr/bin/env bash
# Build nazo-os, susun FAT tree untuk ESP, lalu boot di QEMU.
#
# Jalan di Linux dan macOS. Di Windows pakai scripts/run.ps1.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if ! rustc --version 2>/dev/null | grep -q nightly; then
	echo "error: a nightly Rust toolchain is required (the limine crate uses nightly features)." >&2
	echo "       Use rustup, or run: nix develop" >&2
	exit 1
fi

TARGET="x86_64-unknown-none"
LIMINE_VERSION="${LIMINE_VERSION:-12.11.3}"
LIMINE_CACHE="$ROOT/.cache/limine/$LIMINE_VERSION"
RELEASE="${RELEASE:-1}"

cargo_flags=()
out_dir="debug"
if [[ "$RELEASE" == "1" ]]; then
	cargo_flags+=(--release)
	out_dir="release"
fi

build() {
	echo "==> building kernel and user programs ($out_dir)"
	cargo build -p kernel -p user --target "$TARGET" "${cargo_flags[@]}"
}

find_limine() {
	local dir
	if [[ -n "${LIMINE_DIR:-}" && -f "$LIMINE_DIR/BOOTX64.EFI" ]]; then
		printf '%s\n' "$LIMINE_DIR"
		return 0
	fi
	for dir in \
		"$LIMINE_CACHE" \
		"$ROOT/boot/limine" \
		/usr/share/limine \
		/usr/local/share/limine \
		/opt/homebrew/share/limine; do
		if [[ -f "$dir/BOOTX64.EFI" ]]; then
			printf '%s\n' "$dir"
			return 0
		fi
	done
	return 1
}

fetch_limine() {
	local url="https://github.com/limine-bootloader/limine/releases/download/v$LIMINE_VERSION/limine-binary.tar.gz"
	echo "==> downloading Limine $LIMINE_VERSION"
	mkdir -p "$LIMINE_CACHE"
	if command -v curl >/dev/null 2>&1; then
		curl -fsSL "$url" | tar -xz -C "$LIMINE_CACHE" --strip-components=1
	elif command -v wget >/dev/null 2>&1; then
		wget -qO- "$url" | tar -xz -C "$LIMINE_CACHE" --strip-components=1
	else
		echo "error: need curl or wget to download Limine, or set LIMINE_DIR" >&2
		return 1
	fi
}

find_ovmf() {
	local qemu_share
	if [[ -n "${OVMF_CODE:-}" && -r "$OVMF_CODE" ]]; then
		printf '%s\n' "$OVMF_CODE"
		return 0
	fi
	qemu_share="$(dirname "$(command -v qemu-system-x86_64)")/../share/qemu"
	for candidate in \
		"$qemu_share/edk2-x86_64-code.fd" \
		/opt/homebrew/share/qemu/edk2-x86_64-code.fd \
		/usr/share/OVMF/OVMF_CODE.fd \
		/usr/share/edk2/x64/OVMF_CODE.4m.fd \
		/usr/share/qemu/edk2-x86_64-code.fd \
		/usr/local/share/qemu/edk2-x86_64-code.fd; do
		if [[ -r "$candidate" ]]; then
			printf '%s\n' "$candidate"
			return 0
		fi
	done
	return 1
}

image() {
	local limine
	if ! limine="$(find_limine)"; then
		fetch_limine
		limine="$(find_limine)"
	fi

	echo "==> assembling esp/"
	rm -rf esp
	mkdir -p esp/EFI/BOOT esp/boot/nazo
	cp "$limine/BOOTX64.EFI" esp/EFI/BOOT/BOOTX64.EFI
	cp boot/limine.conf esp/limine.conf
	cp "target/$TARGET/$out_dir/kernel" esp/boot/nazo/kernel
	cp "target/$TARGET/$out_dir/init" esp/boot/nazo/init
	cp "target/$TARGET/$out_dir/sh" esp/boot/nazo/sh
	# Driver FAT QEMU harus bisa menyentuh file (sumber di Nix store read-only).
	chmod -R u+w esp
}

run_qemu() {
	local ovmf
	if ! ovmf="$(find_ovmf)"; then
		echo "error: OVMF firmware not found. Set OVMF_CODE to edk2-x86_64-code.fd." >&2
		exit 1
	fi

	local qemu_args=(
		-m 512M
		-drive "if=pflash,format=raw,readonly=on,file=$ovmf"
		-drive "format=raw,file=fat:rw:esp"
	)
	local -a extra=()
	if [[ -n "${QEMU_ARGS:-}" ]]; then
		read -r -a extra <<<"$QEMU_ARGS"
		qemu_args+=("${extra[@]}")
	else
		qemu_args+=(-serial stdio -no-reboot)
	fi

	echo "==> running QEMU (Ctrl+C to quit)"
	exec qemu-system-x86_64 "${qemu_args[@]}"
}

case "${1:-run}" in
build)
	build
	;;
run)
	build
	image
	run_qemu
	;;
clean)
	rm -rf esp .cache/limine
	;;
*)
	echo "usage: $0 [run|build|clean]" >&2
	exit 1
	;;
esac
