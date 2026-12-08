# nazo-os - Arsitektur

Tujuan: OS edukasi x86_64 UEFI, dibangun dengan Limine, mencakup Ring 0
(kernel) dan Ring 3 (system library + program). Jaga struktur tetap kecil dan
tambah file hanya kalau memang perlu.

## Seluruh repo

```text
nazo-os/
├── Cargo.toml              # workspace: shared, kernel, user
├── rust-toolchain.toml     # nightly + x86_64-unknown-none
├── .cargo/config.toml      # flag compiler untuk target bare-metal
│
├── shared/                 # satu file: nomor syscall + Errno
│   └── src/lib.rs
│
├── kernel/                 # Ring 0
│   ├── Cargo.toml
│   ├── linker.ld
│   └── src/
│       ├── main.rs         # _start, urutan init, panic handler
│       ├── boot.rs         # request Limine + memory map + modul
│       ├── console.rs      # output serial (framebuffer nanti)
│       ├── cpu.rs          # GDT, IDT, exception, TSS
│       ├── mem.rs          # frame allocator, heap, page table
│       ├── task.rs         # task + scheduler round-robin
│       ├── syscall.rs      # tabel int 0x80
│       └── elf.rs          # loader program user
│
├── user/                   # Ring 3: satu crate, library + program
│   ├── Cargo.toml
│   └── src/
│       ├── lib.rs          # makro _start, print!, stub syscall
│       └── bin/
│           ├── init.rs     # program pertama
│           └── sh.rs       # shell kecil
│
├── boot/                   # aset bootloader, bukan Rust
│   └── limine.conf
├── scripts/                # build + susun esp/ + qemu
│   ├── run.sh              # Linux / macOS
│   └── run.ps1             # Windows
├── docs/architecture.md
└── esp/                    # hasil generate, gitignored
```

Tiga crate, satu tugas:

| Crate | Ring | Isi |
|---|---|---|
| `shared` | - | Konstanta `u64` nomor syscall dan `Errno`. Dipakai kedua sisi supaya tidak melenceng. |
| `kernel` | 0 | Seluruh kernel. Satu folder `src/` datar, dipisah per topik. |
| `user` | 3 | Library (system library) plus program `init` dan `sh`. |

Aturan keras satu-satunya: kernel tidak pernah link kode user, dan kode user
hanya menjangkau kernel lewat syscall. Sisanya bebas dipindah.

## Pembagian ring

```text
Ring 0   kernel/      semua yang privileged
Ring 3   user/lib.rs  system library, di-link statis ke tiap program
Ring 3   user/bin/*   aplikasi
(Ring 2  opsional nanti: layanan driver tepercaya, belum perlu sekarang)
```

"System library" bukan ring terpisah: itu kode Ring 3 biasa yang di-link ke
program, seperti libc. Ring 2 baru berguna kalau kamu ingin layanan tepercaya
melakukan port I/O tanpa syscall. Lewati dulu.

## Cara boot

1. QEMU menjalankan OVMF, yang menjalankan `esp/EFI/BOOT/BOOTX64.EFI`
   (Limine).
2. Limine membaca `esp/limine.conf`, memuat `kernel` dan program
   `init`/`sh`, menyiapkan direct map memori fisik, lalu lompat ke kernel
   dalam mode 64-bit.
3. `kernel/src/main.rs` menjalankan `_start`, memanggil
   `boot::print_summary`, `mem::init`, lalu halt.
4. Nanti kernel memuat `init` dari modul Limine dan turun ke Ring 3.
5. `init` memanggil `write` lewat `int 0x80`.

`limine.conf`:

```text
timeout: 3
/Nazo OS
    protocol: limine
    kaslr: no
    kernel_path: boot():/boot/nazo/kernel
    module_path: boot():/boot/nazo/init
    module_path: boot():/boot/nazo/sh
```

## Limine dalam satu paragraf

Limine adalah bootloader (mirip GRUB, tapi dibuat untuk OS hobi). Crate
`limine` memberi jawaban bertipe untuk "request": beberapa nilai `static` di
`boot.rs` yang diletakkan di section linker `.requests`. Yang berguna:

- `HhdmRequest` - offset HHDM. `virt = phys + offset` untuk semua RAM, jadi
  kernel bisa membaca halaman fisik mana pun tanpa membuat mapping.
- `MemmapRequest` - peta memori fisik.
- `FramebufferRequest` - alamat dan ukuran layar.
- `ModulesRequest` - file yang dimuat Limine (`init`, `sh`).
- `RsdpRequest` - tabel ACPI (nanti).
- `StackSizeRequest` - minta stack boot lebih besar.
- `PagingModeRequest` - minta paging 4 level.
- `EntryPointRequest` - arahkan Limine ke `_start`.

Tiga section request (`.requests_start`, `.requests`, `.requests_end`)
harus dipertahankan oleh `linker.ld`. Response berada di memori yang bisa
direklaim bootloader: salin memory map dan byte modul ke memori kernel sebelum
frame-nya dipakai ulang.

## Build dan menjalankan

Skrip yang sama bekerja di semua OS:

```bash
./scripts/run.sh          # Linux / macOS
.\scripts\run.ps1         # Windows
./scripts/run.sh build    # build saja
```

Skrip membangun `kernel` dan `user` untuk `x86_64-unknown-none`,
mengunduh Limine versi pin ke `.cache/limine/` kalau `LIMINE_DIR` tidak
diset, menyusun `esp/`, lalu menjalankan QEMU dengan OVMF. `LIMINE_DIR`,
`OVMF_CODE`, `QEMU_ARGS`, dan `RELEASE` menimpa default.

`rust-toolchain.toml`: `nightly-2026-11-26` (crate `limine` butuh
nightly), target `x86_64-unknown-none`. `flake.nix`: toolchain nightly,
`qemu`, dan `limine` di Linux; mengekspor `LIMINE_DIR` dan `OVMF_CODE`.

Tanpa xtask, tanpa build-std, tanpa crate boot terpisah. Kalau simbol
`memcpy`/`memset` hilang saat link, tambahkan `support.rs` kecil atau
aktifkan `-Zbuild-std-features=compiler-builtins-mem`.

## Memori secara sederhana

- `mem.rs` nanti memiliki bitmap frame 4 KiB dari memory map.
- Heap adalah potongan frame yang diakses lewat offset HHDM.
- Tiap proses dapat page table tingkat atas (PML4) baru. Bagian kernel disalin
  dari tabel aktif; halaman user di bagian bawah.
- Program user saat ini dibangun sebagai static PIE; di M3 pilih link di alamat
  tetap (ET_EXEC di `0x400000`) atau proses relokasi `R_X86_64_RELATIVE`.

## Tonggak

| Tahap | Hasil |
|---|---|
| 1 | Limine boot kernel; serial mencetak "hello" dan ukuran memory map |
| 2 | Exception mencetak panic; frame allocator + heap bekerja |
| 3 | Interrupt timer + task kernel round-robin |
| 4 | TSS, user mode, `int 0x80`, `init` mencetak lewat `write` |
| 5 | `sh` jalan; ramfs dari modul Limine; `exec`/`exit`/`wait` |
| 6 | Opsional: layanan Ring 2, IPC, driver lain |

## Belum sekarang

SMP, APIC/ACPI, disk, network, dynamic linking, PIE/KASLR, paging 5 level,
konsol teks framebuffer, Ring 2.

## Istilah

- **Ring / CPL** - level privilege CPU. 0 = kernel, 3 = user. 1 dan 2 tidak
  dipakai.
- **Limine** - bootloader.
- **HHDM** - mapping di mana alamat fisik `p` berada di `p + offset`.
- **Syscall** - `int 0x80` dari kode user ke kernel.
- **ELF** - format file executable. `kernel`, `init`, `sh` adalah file ELF.
- **PML4 / CR3** - page table akar; CR3 menunjuk ke yang aktif.
