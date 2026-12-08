//! Semua interaksi dengan Limine ada di sini.
//!
//! Static request diletakkan di section linker `.requests`; Limine mengisinya
//! sebelum lompat ke `_start`. Setiap respons hanya valid sampai memori
//! bootloader-reclaimable dipakai ulang (lihat `mem::init` nanti).

use limine::paging::PagingMode;
use limine::request::{
    EntryPointRequest, FramebufferRequest, HhdmRequest, MemmapRequest, ModulesRequest,
    PagingModeRequest, RsdpRequest, StackSizeRequest,
};
use limine::{BaseRevision, RequestsEndMarker, RequestsStartMarker};

use crate::println;

#[used]
#[unsafe(link_section = ".requests_start")]
static REQUESTS_START: RequestsStartMarker = RequestsStartMarker::new();

#[unsafe(link_section = ".requests")]
static BASE_REVISION: BaseRevision = BaseRevision::new();

#[unsafe(link_section = ".requests")]
static HHDM: HhdmRequest = HhdmRequest::new();

#[unsafe(link_section = ".requests")]
static MEMMAP: MemmapRequest = MemmapRequest::new();

#[unsafe(link_section = ".requests")]
static FRAMEBUFFER: FramebufferRequest = FramebufferRequest::new();

#[unsafe(link_section = ".requests")]
static MODULES: ModulesRequest = ModulesRequest::new();

#[unsafe(link_section = ".requests")]
static RSDP: RsdpRequest = RsdpRequest::new();

#[unsafe(link_section = ".requests")]
static PAGING: PagingModeRequest = PagingModeRequest::new_exact(PagingMode::X86_64_4LVL);

#[unsafe(link_section = ".requests")]
static STACK: StackSizeRequest = StackSizeRequest::new(128 * 1024);

#[unsafe(link_section = ".requests")]
static ENTRY: EntryPointRequest = EntryPointRequest::new(crate::_start);

#[used]
#[unsafe(link_section = ".requests_end")]
static REQUESTS_END: RequestsEndMarker = RequestsEndMarker::new();

pub fn check_revision() -> bool {
    BASE_REVISION.is_supported()
}

pub fn hhdm_offset() -> Option<u64> {
    HHDM.response().map(|response| response.offset)
}

pub fn memory_map() -> Option<&'static [&'static limine::memmap::Entry]> {
    MEMMAP.response().map(|response| response.entries())
}

/// (alamat, lebar, tinggi, pitch) framebuffer pertama, kalau ada.
pub fn framebuffer() -> Option<(u64, u64, u64, u64)> {
    let response = FRAMEBUFFER.response()?;
    let framebuffer = response.framebuffers().first()?;
    Some((
        framebuffer.address() as u64,
        framebuffer.width,
        framebuffer.height,
        framebuffer.pitch,
    ))
}

pub fn modules() -> Option<&'static [&'static limine::file::File]> {
    MODULES.response().map(|response| response.modules())
}

pub fn rsdp() -> Option<u64> {
    RSDP.response().map(|response| response.address as u64)
}

pub fn paging_mode() -> Option<PagingMode> {
    PAGING.response().map(|response| response.mode)
}

pub fn entry_request_honored() -> bool {
    ENTRY.response().is_some()
}

pub fn stack_request_honored() -> bool {
    STACK.response().is_some()
}

pub fn print_summary() {
    if check_revision() {
        println!("boot: Limine base revision: ok");
    } else {
        println!(
            "boot: Limine base revision: unsupported (actual {:?})",
            BASE_REVISION.actual_revision()
        );
    }

    match hhdm_offset() {
        Some(offset) => println!("boot: HHDM offset: 0x{:x}", offset),
        None => println!("boot: HHDM offset: missing"),
    }

    match memory_map() {
        Some(map) => println!("boot: memory regions: {}", map.len()),
        None => println!("boot: memory map: missing"),
    }

    match framebuffer() {
        Some((address, width, height, pitch)) => {
            println!(
                "boot: framebuffer: {}x{} pitch {} at 0x{:x}",
                width, height, pitch, address
            );
        }
        None => println!("boot: framebuffer: missing"),
    }

    println!(
        "boot: requests honored: entry {}, stack {}",
        entry_request_honored(),
        stack_request_honored()
    );

    if let Some(mode) = paging_mode() {
        println!("boot: paging mode: {:?}", mode);
    }

    if let Some(address) = rsdp() {
        println!("boot: RSDP: 0x{:x}", address);
    }

    if let Some(modules) = modules() {
        for file in modules {
            println!(
                "boot: module: {} ({} bytes)",
                file.path(),
                file.data().len()
            );
        }
    }
}
