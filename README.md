# nazo-os

OS x86_64 kecil yang ditulis dengan Rust. Boot lewat UEFI memakai
[Limine](https://limine-bootloader.org/), mulai di long mode 64-bit, dan
disiapkan untuk berkembang dari Ring 0 (kernel) sampai Ring 3 (system library
dan program user).

> **Status:** M0. Kernel sudah boot, mencetak banner, memory map Limine, HHDM,
> dan info framebuffer lewat serial, lalu halt. Scheduling, syscall, dan user
> mode masih stub.

## Kebutuhan

Kamu butuh toolchain Rust **nightly** (crate `limine` memakai fitur nightly),
QEMU, dan firmware UEFI OVMF. Limine diunduh otomatis saat pertama kali
dijalankan.

| | Linux | macOS | Windows |
|---|---|---|---|
| Rust | rustup | rustup | rustup (toolchain MSVC) |
| Emulator | `qemu-system-x86` | `qemu` (Homebrew) | QEMU for Windows |
| Firmware | OVMF / edk2 | termasuk di QEMU | termasuk di QEMU |
| Shell | bash | bash | PowerShell 5.1+ |

`rust-toolchain.toml` mem-pin `nightly-2026-11-26` dan target
`x86_64-unknown-none`, jadi rustup memasang keduanya saat perintah `cargo`
pertama. Untuk pindah ke nightly yang lebih baru, ubah satu tanggal itu.
Tidak ada yang dipasang secara global selain itu.

### Linux

```bash
# Debian / Ubuntu
sudo apt install qemu-system-x86 ovmf curl

# Arch
sudo pacman -S qemu-system-x86 edk2-ovmf curl
```

Pasang Rust lewat [rustup](https://rustup.rs). Kalau `rustc --version` belum
menampilkan `nightly`, file toolchain belum terbaca — jalankan cargo dari
root repo.

### macOS

```bash
brew install qemu
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
```

Di Apple Silicon, QEMU mengemulasi x86_64 lewat software. Tetap jalan, tapi
boot lebih lambat daripada di Intel Mac atau Linux.

### Windows

1. Pasang Rust dengan [rustup-init.exe](https://rustup.rs) dan workload
   **Desktop development with C++** dari Visual Studio Build Tools (dibutuhkan
   untuk build script di host).
2. Pasang QEMU for Windows dari <https://qemu.weilnetz.de/> (atau
   `winget install SoftwareFreedomConservancy.QEMU`), lalu pastikan folder
   instalasinya (misalnya `C:\Program Files\qemu`) ada di `PATH`. Installer
   membawa OVMF di `C:\Program Files\qemu\share\edk2-x86_64-code.fd`.
3. Buka PowerShell di root repo, lalu jalankan `./scripts/run.ps1`.

Kalau PowerShell memblokir skrip:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\run.ps1
```

### Nix (opsional, Linux dan macOS)

```bash
nix develop
./scripts/run.sh
```

Flake menyediakan Rust nightly dengan target, QEMU, dan Limine di Linux.
`direnv allow` memuatnya otomatis.

## Menjalankan

```bash
# Linux / macOS
./scripts/run.sh

# Windows
.\scripts\run.ps1
```

Skrip ini:

1. membangun `kernel` dan `user` untuk `x86_64-unknown-none`;
2. mengunduh Limine ke `.cache/limine/<versi>` kalau belum ada;
3. menyusun FAT tree di `esp/` (`EFI/BOOT/BOOTX64.EFI`, `limine.conf`,
   kernel, `init`, `sh`);
4. menjalankan QEMU dengan OVMF dan `-serial stdio`.

Keluaran serial yang diharapkan (alamat dan ukuran tergantung firmware dan
setelan QEMU):

```text
nazo-os kernel v0.1.0
----------------------------------------
boot: Limine base revision: ok
boot: HHDM offset: 0x...
boot: memory regions: N
boot: framebuffer: 1280x800 pitch 5120 at 0x...
boot: requests honored: entry true, stack true
boot: module: /boot/nazo/init (... bytes)
boot: module: /boot/nazo/sh (... bytes)
mem: ... KiB usable across N regions
----------------------------------------
nazo-os: boot complete, halting
```

Perintah berguna:

```bash
./scripts/run.sh build     # build saja
./scripts/run.sh clean     # hapus esp/ dan cache Limine

RELEASE=0 ./scripts/run.sh               # build debug
QEMU_ARGS="-nographic" ./scripts/run.sh  # konsol serial headless
```

## Struktur proyek

```text
.
├── shared/                  # nomor syscall dan Errno, dipakai kedua sisi
├── kernel/                  # Ring 0
│   ├── linker.ld
│   └── src/
│       ├── main.rs          # _start, urutan boot, panic handler
│       ├── boot.rs          # request dan response Limine
│       ├── console.rs       # output serial COM1
│       ├── cpu.rs           # halt dulu; GDT/IDT/TSS nanti
│       ├── mem.rs           # ringkasan RAM; frame/heap nanti
│       ├── task.rs          # scheduler (belum diisi)
│       ├── syscall.rs       # int 0x80 (belum diisi)
│       └── elf.rs           # loader program user (belum diisi)
├── user/                    # Ring 3
│   ├── src/lib.rs           # print!, stub syscall, makro entry!
│   └── src/bin/{init,sh}.rs
├── boot/limine.conf         # konfigurasi bootloader
├── scripts/{run.sh,run.ps1} # build + image + QEMU
├── docs/architecture.md
└── esp/                     # volume boot hasil generate (gitignored)
```

Aturannya cuma satu: kernel tidak pernah link kode user, dan program user
hanya bicara ke kernel lewat syscall.

## Build manual

```bash
cargo build -p kernel -p user --target x86_64-unknown-none --release
cargo kcheck        # alias: check kernel + user untuk target bare-metal
```

`cargo build` biasa di root hanya membangun crate `shared` (default member
workspace). Pakai skrip atau perintah di atas.

## Variabel lingkungan

| Variabel | Default | Arti |
|---|---|---|
| `LIMINE_DIR` | otomatis | Folder yang berisi `BOOTX64.EFI` |
| `LIMINE_VERSION` | `12.11.3` | Versi yang diunduh kalau Limine tidak ada |
| `OVMF_CODE` | otomatis | Path firmware OVMF |
| `QEMU_ARGS` | `-serial stdio -no-reboot` | Argumen QEMU tambahan |
| `RELEASE` | `1` | `0` untuk build debug |

## Pemecahan masalah

**`#![feature] may not be used on the stable release channel`**
Kamu masih di stable. Jalankan cargo dari root repo supaya
`rust-toolchain.toml` memilih nightly yang dipin, atau jalankan
`rustup toolchain install nightly-2026-11-26`.

**`can't find crate for core`**
Target bare-metal belum terpasang: `rustup target add x86_64-unknown-none`.

**Unduhan Limine gagal** (proxy, offline, CI): unduh `limine-binary.tar.gz`
dari halaman rilis Limine, ekstrak, lalu arahkan `LIMINE_DIR` ke folder yang
berisi `BOOTX64.EFI`.

**OVMF tidak ditemukan:** set `OVMF_CODE` ke `edk2-x86_64-code.fd`,
`OVMF_CODE.fd`, atau `OVMF_CODE.4m.fd`.

**Tidak ada output serial:** pastikan QEMU jalan dengan `-serial stdio`;
jendela grafis tetap menampilkan menu Limine selama tiga detik. Di Windows,
jalankan skrip PowerShell dari root repo.

**`qemu-system-x86_64` tidak dikenali (Windows):** tambahkan folder instalasi
QEMU (misalnya `C:\Program Files\qemu`) ke `PATH`, lalu buka terminal baru.

**Keluar dari QEMU:** tutup jendelanya atau tekan `Ctrl+C` di terminal.

## Rencana

| Tahap | Target |
|---|---|
| M0 | Boot, banner serial, memory map (selesai) |
| M1 | Exception, frame allocator, heap, page table sendiri |
| M2 | Timer dan scheduler round-robin |
| M3 | Ring 3, `int 0x80`, loading ELF, `init` jalan |
| M4 | `sh`, ramfs, file descriptor, `exec`/`wait` |
| M5 | Opsional: layanan Ring 2, IPC, driver lain |

Lihat [docs/architecture.md](docs/architecture.md) untuk alasan di balik
bentuk proyek ini, dan [docs/roadmap.md](docs/roadmap.md) untuk langkah
berikutnya.
