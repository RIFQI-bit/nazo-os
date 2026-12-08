//! Setup memori.
//!
//! M0 hanya menghitung RAM yang usable supaya log boot membuktikan memory map
//! sudah diterima.

use limine::memmap::MEMMAP_USABLE;

use crate::{boot, println};

pub fn init() {
    let Some(map) = boot::memory_map() else {
        println!("mem: no memory map, cannot continue");
        return;
    };

    let mut usable_bytes: u64 = 0;
    for entry in map {
        if entry.type_ == MEMMAP_USABLE {
            usable_bytes = usable_bytes.saturating_add(entry.length);
        }
    }

    println!(
        "mem: {} KiB usable across {} regions",
        usable_bytes / 1024,
        map.len()
    );

    // TODO(M1): bitmap frame, heap, page table kernel.
}
