# Rencana

M0 selesai: Limine boot kernel, banner serial jalan, dan memory map tercetak.
Sisanya rencana, satu milestone sekali jalan.

Jaga tiap milestone tetap bisa dikirim: build, boot, lihat baris baru di
serial, lalu lanjut. Jangan bikin abstraksi kosong untuk milestone berikutnya.

## M1 - Exception dan memori

Sentuh: `kernel/src/cpu.rs`, `kernel/src/mem.rs`.

- GDT dengan segmen kode/data kernel.
- IDT dengan handler untuk `#DE`, `#GP`, `#PF`, `#UD`, double fault, dan
  timer (nanti).
- Output panic memuat frame exception, CR2 untuk page fault, dan RIP.
- Salin memory map Limine ke array milik kernel **sebelum** frame
  bootloader-reclaimable dipakai ulang.
- Frame allocator bitmap di atas `MEMMAP_USABLE`, dikurangi kernel, modul,
  framebuffer, ACPI, dan area bootloader.
- Heap: allocator linked-list di atas potongan frame yang diakses lewat offset
  HHDM; implementasikan `GlobalAlloc`.
- Bangun PML4 kernel sendiri (salin entri upper-half dari CR3 Limine) dan load
  CR3.

Selesai kalau: `int3` atau pembagian nol yang disengaja mencetak panic rapi,
dan `Vec` serta `Box` dari `alloc` bekerja.

## M2 - Timer dan task

Sentuh: `kernel/src/task.rs`, `kernel/src/cpu.rs`, `kernel/src/mem.rs`.

- PIT 100 Hz, IRQ0 lewat IDT.
- Struct thread kernel dengan stack dan context yang disimpan.
- Context switch di assembly, scheduling round-robin.
- Helper `sleep` / `yield` untuk thread kernel.

Selesai kalau: dua task kernel mencetak bergantian dan prompt shell tetap
responsif.

## M3 - Ring 3

Sentuh: `kernel/src/cpu.rs`, `kernel/src/elf.rs`, `kernel/src/syscall.rs`,
`kernel/src/mem.rs`, `user/`.

- TSS dengan `rsp0` untuk perpindahan stack saat syscall/interrupt.
- Page table user: lower half bisa diakses user, upper half kernel.
- Loader ELF64 untuk modul Limine; map `PT_LOAD`, nolkan `.bss`, stack user.
- Gate `int 0x80` di DPL 3, tabel dispatch, `write` dan `exit`.
- `iretq` ke user mode.
- Link program user di alamat tetap (ET_EXEC) atau terapkan relokasi
  `R_X86_64_RELATIVE` untuk static PIE.

Selesai kalau: `init` jalan di CPL 3 dan `println!`-nya sampai ke serial.

## M4 - System library dan shell

Sentuh: `user/`, `kernel/src/syscall.rs`, `kernel/src/fs/` (file atau folder
baru).

- `open` / `read` / `close`, tabel file descriptor.
- ramfs dari byte modul Limine, jadi `/init` dan `/sh` ada.
- `exec` / `wait` / `getpid`.
- `brk` dan allocator user-space di `user/src/lib.rs`.
- `sh` sungguhan yang membaca satu baris dan menjalankan `/sh` lagi (atau
  sebuah perintah).

Selesai kalau: `sh` mulai dari `init`, dan `exec` mengganti proses yang
sedang berjalan.

## M5 - Opsional

- APIC / IOAPIC menggantikan PIC.
- Konsol teks framebuffer (serial tetap jadi sumber kebenaran).
- IPC (message queue atau pipe).
- Layanan driver Ring 2, hanya kalau kamu ingin mendemonstrasikan tier
  tambahan itu.
- Driver lain: keyboard, disk, enumerasi PCI.

## Aturan pertumbuhan

- Satu file boleh tumbuh sampai sekitar 400 baris; pecah jadi folder kalau
  sudah mengganggu.
- Crate baru hanya kalau batasnya nyata (kernel vs user vs ABI shared).
- Jaga kernel bebas `std` dan `limine` hanya di `boot.rs`.
- Tiap milestone diakhiri uji boot di ketiga OS host.
