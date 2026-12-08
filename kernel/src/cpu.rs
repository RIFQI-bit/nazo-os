//! Setup CPU. M0 hanya butuh cara untuk berhenti.

/// Hentikan CPU sampai interrupt berikutnya, selamanya.
pub fn halt_loop() -> ! {
    loop {
        // Keamanan: `cli` dan `hlt` valid di CPL 0.
        unsafe {
            core::arch::asm!("cli; hlt", options(nomem, nostack));
        }
    }
}
