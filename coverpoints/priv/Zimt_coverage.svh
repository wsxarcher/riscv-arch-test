///////////////////////////////////////////
//
// RISC-V Architectural Functional Coverage Covergroups
//
// Zimt memory tagging: the Zimt instructions and the MOP.RR encodings around them, with memory tagging
// disabled and enabled, in M, S, U, VS and VU modes; settag and checktag with memory tagging enabled, which store
// and check tags in the tag tables of Svatag and Smvatag; the implicit tag checks of loads and stores (and of LR/SC,
// AMOs, cbo.zero and vector loads and stores), with Bare translation, with first-stage paging (PTE.MTAG: tagged-data
// pages, user pages, accesses over two pages and tagcheck-exempt code pages, also of VS-mode and through MPRV of
// U-mode and VU-mode), with mstatus.MPRV and MTAG_I, with hstatus.MTAG_I, and of HLV and HSV (hstatus.MTAG_I,
// two-stage translation, GVA); the protection of the tag storage (Svatag: the access faults of the regular accesses
// and settags in the VITT range of their mode, at its edges, in S-mode, U-mode, VS-mode and VU-mode, through MPRV, of
// HLV and HSV, also in HU-mode, and none of HLVX or with memory tagging disabled; with Svukte, which Svatag depends on,
// the page faults of the tag accesses of U-mode and VU-mode in the upper half); the MT_MODE fields, the MTAG_I bits
// and the tag generation exclusion mask CSRs; mstateen0.MT and hstateen0.MT (Smstateen and Ssstateen), which gate the
// access to the S-level and H-level CSRs of Zimt and Svatag; and the software-check exception (cause 18) in the
// delegation and cause CSRs.
//
// SPDX-License-Identifier: Apache-2.0
//
////////////////////////////////////////////////////////////////////////////////////////////////

`define COVER_ZIMT

// The VITT ranges of M-mode (Smvatag) and of a mode with Bare first-stage address translation (Svatag) are
// implementation-defined. The tests whose loads, stores or settags run with memory tagging enabled there take them as
// empty, and they and the bins that only they cover exist only without the extension or for a config that declares
// the range empty (SMVATAG_NO_M_MODE_VITT_RANGE, SVATAG_NO_BARE_VITT_RANGE in its experimental_params)
`ifndef SMVATAG_SUPPORTED
    `define ZIMT_NO_M_VITT_RANGE
`elsif UDB_SMVATAG_NO_M_MODE_VITT_RANGE
    `define ZIMT_NO_M_VITT_RANGE
`endif
`ifndef SVATAG_SUPPORTED
    `define ZIMT_NO_BARE_VITT_RANGE
`elsif UDB_SVATAG_NO_BARE_VITT_RANGE
    `define ZIMT_NO_BARE_VITT_RANGE
`endif

// Both mseccfg.PMM and menvcfg.PMM can be enabled at once with different PMLENs (7 vs 16), so cp_checktag_mprv_m_pmm
// can distinguish S-mode's pointer masking from M-mode's without turning mseccfg.PMM off while mseccfg.MT_MODE is set
`ifdef UDB_SUPPORTED_PMLEN_SMMPM_7
`ifdef UDB_SUPPORTED_PMLEN_SMNPM_16
    `define ZIMT_MPRV_DIFF_PMM
`endif
`endif
`ifdef UDB_SUPPORTED_PMLEN_SMMPM_16
`ifdef UDB_SUPPORTED_PMLEN_SMNPM_7
    `define ZIMT_MPRV_DIFF_PMM
`endif
`endif

// SDTRIG_MCONTROL6_ANY: one of the triggers 0-15 supports mcontrol6, as the trigger tests (Zimt_Sm_trigger) use the
// first of them, like the Sdtrig tests
`include "general/RISCV_coverage_sdtrig_derived.svh"

// The bytes of the cache block that cbo.zero zeroes (UDB_CACHE_BLOCK_SIZE; 64 without the parameter)
`ifdef UDB_CACHE_BLOCK_SIZE
    `define ZIMT_CBO_BLOCK_BYTES (64'(`UDB_CACHE_BLOCK_SIZE))
`else
    `define ZIMT_CBO_BLOCK_BYTES 64'd64
`endif

// xMT_MODE of the mode the instruction executes in: MT_MODE (bits 35:34) of mseccfg (M), menvcfg (S/HS),
// henvcfg (VS) or senvcfg (U and VU)
function automatic logic [1:0] zimt_mt_mode(ins_t ins);
    logic [11:0] csr;
    case ({ins.prev.mode_virt, ins.prev.mode})
        3'b011:  csr = CSR_MSECCFG;
        3'b001:  csr = CSR_MENVCFG;
        3'b101:  csr = CSR_HENVCFG;
        default: csr = CSR_SENVCFG;
    endcase
    return 2'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, csr) >> 34);
endfunction

// The MOP.RR.1 or MOP.RR.0 encodings of cp_mop_rr_not_zimt, which each miss one condition of a Zimt instruction:
//   0-15: MOP.RR.1, rd != x0, bit 24 = 1, by imm4 (neither gentag nor addtag)
//   16:   MOP.RR.1, rd != x0, rs1 != x0, bits 24:20 = 0 (neither gentag nor addtag)
//   17:   MOP.RR.1, rd = x0, rs1 != x0, bit 24 = 1 (not checktag)
//   18:   MOP.RR.1, rd = rs1 = x0 (not checktag)
//   19:   MOP.RR.0, rd != x0 (not settag)
//   20:   MOP.RR.0, rd = x0, rs1 != x0, bit 24 = 1 (not settag)
//   21:   MOP.RR.0, rd = rs1 = x0 (not settag)
//   31:   any other instruction
function automatic logic [4:0] zimt_mop_rr_not_zimt(ins_t ins);
    logic [31:0] insn = ins.current.insn;
    logic rd_x0 = (insn[11:7] == 5'd0);
    logic rs1_x0 = (insn[19:15] == 5'd0);
    if (insn ==? MOP_RR_1) begin
        if (!rd_x0 && insn[24]) return {1'b0, insn[23:20]};
        if (!rd_x0 && !rs1_x0 && insn[24:20] == 5'd0) return 5'd16;
        if (rd_x0 && !rs1_x0 && insn[24]) return 5'd17;
        if (rd_x0 && rs1_x0) return 5'd18;
    end else if (insn ==? MOP_RR_0) begin
        if (!rd_x0) return 5'd19;
        if (!rs1_x0 && insn[24]) return 5'd20;
        if (rs1_x0) return 5'd21;
    end
    return 5'd31;
endfunction

// gentag: MOP.RR.1 with bit 24 = 0, imm4 = 0, rs1 = x0 and rd != x0
function automatic bit zimt_is_gentag(ins_t ins);
    return (ins.current.insn ==? MOP_RR_1) && (ins.current.insn[24:15] == 10'd0) && (ins.current.insn[11:7] != 5'd0);
endfunction

// addtag: MOP.RR.1 with bit 24 = 0, imm4 != 0 and rd != x0
function automatic bit zimt_is_addtag(ins_t ins);
    return (ins.current.insn ==? MOP_RR_1) && !ins.current.insn[24] && (ins.current.insn[23:20] != 4'd0) &&
           (ins.current.insn[11:7] != 5'd0);
endfunction

// settag: MOP.RR.0 with bit 24 = 0, rd = x0 and rs1 != x0
function automatic bit zimt_is_settag(ins_t ins);
    return (ins.current.insn ==? MOP_RR_0) && !ins.current.insn[24] && (ins.current.insn[11:7] == 5'd0) &&
           (ins.current.insn[19:15] != 5'd0);
endfunction

// checktag: MOP.RR.1 with bit 24 = 0, rd = x0 and rs1 != x0
function automatic bit zimt_is_checktag(ins_t ins);
    return (ins.current.insn ==? MOP_RR_1) && !ins.current.insn[24] && (ins.current.insn[11:7] == 5'd0) &&
           (ins.current.insn[19:15] != 5'd0);
endfunction

// The loads and stores that implicit tag checks cover, by kind: 0 lb, 1 lh, 2 lw, 3 ld, 4 lbu, 5 lhu, 6 lwu, 8 sb,
// 9 sh, 10 sw, 11 sd, 12 flh, 13 flw, 14 fld, 16 fsh, 17 fsw, 18 fsd, 20 c.lw, 21 c.ld, 22 c.sw, 23 c.sd, 24 c.fld,
// 25 c.fsd, 26 c.lbu, 27 c.lh, 28 c.lhu, 29 c.sb, 30 c.sh; 31 for any other instruction
function automatic logic [4:0] zimt_checked_access(ins_t ins);
    logic [31:0] insn = ins.current.insn;
    if (insn ==? LB)    return 5'd0;
    if (insn ==? LH)    return 5'd1;
    if (insn ==? LW)    return 5'd2;
    if (insn ==? LD)    return 5'd3;
    if (insn ==? LBU)   return 5'd4;
    if (insn ==? LHU)   return 5'd5;
    if (insn ==? LWU)   return 5'd6;
    if (insn ==? SB)    return 5'd8;
    if (insn ==? SH)    return 5'd9;
    if (insn ==? SW)    return 5'd10;
    if (insn ==? SD)    return 5'd11;
    if (insn ==? FLH)   return 5'd12;
    if (insn ==? FLW)   return 5'd13;
    if (insn ==? FLD)   return 5'd14;
    if (insn ==? FSH)   return 5'd16;
    if (insn ==? FSW)   return 5'd17;
    if (insn ==? FSD)   return 5'd18;
    if (insn ==? C_LW)  return 5'd20;
    if (insn ==? C_LD)  return 5'd21;
    if (insn ==? C_SW)  return 5'd22;
    if (insn ==? C_SD)  return 5'd23;
    if (insn ==? C_FLD) return 5'd24;
    if (insn ==? C_FSD) return 5'd25;
    if (insn ==? C_LBU) return 5'd26;
    if (insn ==? C_LH)  return 5'd27;
    if (insn ==? C_LHU) return 5'd28;
    if (insn ==? C_SB)  return 5'd29;
    if (insn ==? C_SH)  return 5'd30;
    return 5'd31;
endfunction

// Whether a kind of zimt_checked_access is a store
function automatic bit zimt_checked_store(logic [4:0] kind);
    return kind inside {[5'd8:5'd11], [5'd16:5'd18], 5'd22, 5'd23, 5'd25, 5'd29, 5'd30};
endfunction

// A 32-bit load or store over two chunks: its bytes, from rs1 + imm, cross a 16-byte boundary
function automatic bit zimt_two_chunks(ins_t ins);
    logic [31:0] insn = ins.current.insn;
    logic [11:0] imm  = insn[5] ? {insn[31:25], insn[11:7]} : insn[31:20];  // STORE and STORE-FP: S-type
    logic [63:0] addr = ins.current.rs1_val + {{52{imm[11]}}, imm};
    if (zimt_checked_access(ins) >= 5'd20) return 1'b0;
    return ({1'b0, addr[3:0]} + (5'd1 << insn[13:12]) - 5'd1) > 5'd15;
endfunction

// Exception that the instruction raised: {2'b01, exception code} from the cause CSR of the mode that took the trap
// (VS-mode, S-mode or M-mode), 0 without a trap, and 8'hff for an interrupt or an exception code above 63
function automatic logic [7:0] zimt_exception(ins_t ins);
    logic [11:0]     cause_csr;
    logic [XLEN-1:0] cause;
    if (!ins.current.trap) return 8'h00;
    if (ins.current.csr_wb[CSR_VSCAUSE])     cause_csr = CSR_VSCAUSE;
    else if (ins.current.csr_wb[CSR_SCAUSE]) cause_csr = CSR_SCAUSE;
    else                                     cause_csr = CSR_MCAUSE;
    cause = get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, cause_csr);
    if (cause[XLEN-1] || (cause[XLEN-2:0] > 63)) return 8'hff;
    return {2'b01, cause[5:0]};
endfunction

// {mstatus.MPRV, mstatus.MPV, mstatus.MPP} before the instruction
function automatic logic [3:0] zimt_mprv_mpp(ins_t ins);
    logic [XLEN-1:0] mstatus = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATUS);
    return {mstatus[17], mstatus[39], mstatus[12:11]};
endfunction

// The compressed loads and stores with sp as the base register: 1 c.lwsp, 2 c.ldsp, 3 c.swsp, 4 c.sdsp, 5 c.fldsp,
// 6 c.fsdsp; 0 for any other instruction
function automatic logic [2:0] zimt_sp_compressed(ins_t ins);
    logic [31:0] insn = ins.current.insn;
    if (insn ==? C_LWSP)  return 3'd1;
    if (insn ==? C_LDSP)  return 3'd2;
    if (insn ==? C_SWSP)  return 3'd3;
    if (insn ==? C_SDSP)  return 3'd4;
    if (insn ==? C_FLDSP) return 3'd5;
    if (insn ==? C_FSDSP) return 3'd6;
    return 3'd0;
endfunction

// The accesses that implicit tag checks do not cover (cp_unchecked_access; issue #136): 1 prefetch.r, 2 prefetch.w,
// 3 cbo.clean, 4 cbo.flush, 5 hlv.d, 6 hsv.d, 7 cbo.inval, 8 prefetch.i; 0 for any other instruction
function automatic logic [3:0] zimt_unchecked_access(ins_t ins);
    logic [31:0] insn = ins.current.insn;
    if (insn ==? PREFETCH_R) return 4'd1;
    if (insn ==? PREFETCH_W) return 4'd2;
    if (insn ==? CBO_CLEAN)  return 4'd3;
    if (insn ==? CBO_FLUSH)  return 4'd4;
    if (insn ==? HLV_D)      return 4'd5;
    if (insn ==? HSV_D)      return 4'd6;
    if (insn ==? CBO_INVAL)  return 4'd7;
    if (insn ==? PREFETCH_I) return 4'd8;
    return 4'd0;
endfunction

// The tests of the accesses that implicit tag checks do not cover need at least one of their extensions: prefetches
// (Zicbop) or cbo.clean/flush/inval (Zicbom) in all modes, and also H in M-mode
`ifdef ZICBOP_SUPPORTED
    `define ZIMT_UNCHECKED_ACCESS
`elsif ZICBOM_SUPPORTED
    `define ZIMT_UNCHECKED_ACCESS
`endif
`ifdef ZIMT_UNCHECKED_ACCESS
    `define ZIMT_UNCHECKED_ACCESS_M
`elsif H_SUPPORTED
    `define ZIMT_UNCHECKED_ACCESS_M
`endif

// The regular accesses that implicit tag checks cover besides the loads and stores of zimt_checked_access
// (cp_checked_regular): 1 lr.d, 2 sc.d, 3 amoadd.d, 4 amoswap.w, 5 cbo.zero, 6 vle64.v, 7 masked vle64.v, 8 vlse64.v,
// 9 vluxei64.v, 10 vle64ff.v, 11 vse64.v, 12 masked vse64.v, 13 vsse64.v, 14 vsuxei64.v; 0 for any other instruction
// (also for the segment loads and stores that share the vector encodings, with nf != 0)
function automatic logic [3:0] zimt_regular_access(ins_t ins);
    logic [31:0] insn = ins.current.insn;
    if (insn ==? LR_D)       return 4'd1;
    if (insn ==? SC_D)       return 4'd2;
    if (insn ==? AMOADD_D)   return 4'd3;
    if (insn ==? AMOSWAP_W)  return 4'd4;
    if (insn ==? CBO_ZERO)   return 4'd5;
    if (insn[31:29] != 3'd0) return 4'd0;
    if (insn ==? VLE64_V)    return insn[25] ? 4'd6 : 4'd7;
    if (insn ==? VLSE64_V)   return 4'd8;
    if (insn ==? VLUXEI64_V) return 4'd9;
    if (insn ==? VLE64FF_V)  return 4'd10;
    if (insn ==? VSE64_V)    return insn[25] ? 4'd11 : 4'd12;
    if (insn ==? VSSE64_V)   return 4'd13;
    if (insn ==? VSUXEI64_V) return 4'd14;
    return 4'd0;
endfunction

// The tests of the regular accesses besides loads and stores need at least one of their extensions: LR/SC, AMOs or
// cbo.zero (Zicboz) in all modes, and also V in M-mode; the misaligned ones LR/SC or AMOs
`ifdef ZAAMO_SUPPORTED
    `define ZIMT_CHECKED_AMO_LRSC
`elsif ZALRSC_SUPPORTED
    `define ZIMT_CHECKED_AMO_LRSC
`endif
`ifdef ZIMT_CHECKED_AMO_LRSC
    `define ZIMT_CHECKED_REGULAR
`elsif ZICBOZ_SUPPORTED
    `define ZIMT_CHECKED_REGULAR
`endif
`ifdef ZIMT_CHECKED_REGULAR
    `define ZIMT_CHECKED_REGULAR_M
`elsif V_SUPPORTED
    `define ZIMT_CHECKED_REGULAR_M
`endif

// MT_MODE of S-mode (menvcfg, bits 3:2) and of M-mode (mseccfg, bits 1:0) before the instruction
function automatic logic [3:0] zimt_mprv_mt(ins_t ins);
    return {2'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MENVCFG) >> 34),
            2'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSECCFG) >> 34)};
endfunction

// The instruction right before a load or store: 1 a byte store with sp as the base register (the tests' store of a
// tag byte), 2 settag; 0 otherwise
function automatic logic [1:0] zimt_order_prev(ins_t ins);
    logic [31:0] insn = ins.prev.insn;
    if ((insn ==? SB) && (insn[19:15] == 5'd2)) return 2'd1;
    if ((insn ==? MOP_RR_0) && !insn[24] && (insn[11:7] == 5'd0) && (insn[19:15] != 5'd0)) return 2'd2;
    return 2'd0;
endfunction

// MODE (bits 63:60) of satp, vsatp or hgatp before the instruction
function automatic logic [3:0] zimt_atp_mode(ins_t ins, logic [11:0] csr);
    return 4'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, csr) >> 60);
endfunction

// The access fault of a load or store of zimt_checked_access: 1 a load access fault of a load, 2 a load access fault of
// a store (its tag load faults), 3 a store/AMO access fault of a store; 0 otherwise
function automatic logic [1:0] zimt_checked_fault(ins_t ins);
    logic [4:0] kind = zimt_checked_access(ins);
    logic [7:0] exc  = zimt_exception(ins);
    if (kind == 5'd31) return 2'd0;
    if (exc == 8'h45)  return zimt_checked_store(kind) ? 2'd2 : 2'd1;
    if (exc == 8'h47)  return 2'd3;
    return 2'd0;
endfunction

// The S-mode settag tests raise store/AMO access faults in the faulting regions of RVMODEL_ACCESS_FAULT_ADDRESS_STORE
// and RVMODEL_ACCESS_FAULT_ADDRESS_LOAD (a page-table walk), and in Svpbmt IO memory
`ifdef RVMODEL_ACCESS_FAULT_ADDRESS_STORE
    `define ZIMT_SETTAG_S_ACCESS_FAULT
`elsif RVMODEL_ACCESS_FAULT_ADDRESS_LOAD
    `define ZIMT_SETTAG_S_ACCESS_FAULT
`elsif SVPBMT_SUPPORTED
    `define ZIMT_SETTAG_S_ACCESS_FAULT
`endif

// Pointer tag of a pointer: its top width bits (4 or 7)
function automatic logic [6:0] zimt_pointer_tag(logic [63:0] ptr, int unsigned width);
    return 7'(ptr >> (64 - width));
endfunction

// addtag: whether the tag of rs1 plus imm4 wraps around the pointer tag width of the mode
function automatic bit zimt_addtag_wraps(ins_t ins);
    int unsigned width = (zimt_mt_mode(ins) == 2'b11) ? 7 : 4;
    return (int'(zimt_pointer_tag(ins.current.rs1_val, width)) + int'(ins.current.insn[23:20])) >= (1 << width);
endfunction

// Active tag generation exclusion mask {high CSR, low CSR} of the mode the instruction executes in:
// mmtagexclude (M), menvmtagexclude (S/HS), henvmtagexclude (VS) or senvmtagexclude (U and VU)
function automatic logic [127:0] zimt_exclusion_mask(ins_t ins);
    logic [11:0] low;
    case ({ins.prev.mode_virt, ins.prev.mode})
        3'b011:  low = 12'h7C0;
        3'b001:  low = 12'h7C2;
        3'b101:  low = 12'h6C0;
        default: low = 12'h5C0;
    endcase
    return {64'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, low + 12'h1)),
            64'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, low))};
endfunction

// Number of tags that the active exclusion mask permits, with the pointer tag width of the mode
function automatic int zimt_permitted_tags(ins_t ins);
    logic [127:0] mask = zimt_exclusion_mask(ins);
    return (zimt_mt_mode(ins) == 2'b11) ? $countones(~mask) : $countones(~mask[15:0]);
endfunction

// MT_MODE field of a value of the CSR that the instruction accesses: VUMT_MODE (bits 51:50) of hstatus,
// MT_MODE (bits 35:34) of mseccfg, menvcfg, senvcfg and henvcfg
function automatic logic [1:0] zimt_mt_field(logic [63:0] value, ins_t ins);
    return 2'(value >> ((ins.current.insn[31:20] == CSR_HSTATUS) ? 50 : 34));
endfunction

// mstatus.MTAG_I (bit 40) before the instruction: with mstatus.MPRV = 1, loads and stores are not checked
function automatic bit zimt_mstatus_mtag_i(ins_t ins);
    return 1'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATUS) >> 40);
endfunction

// A load or store (zimt_checked_access) with mstatus.MTAG_I = 1 that does not use sp as the base register, through a
// pointer with a pointer tag, which raised no exception
function automatic bit zimt_mtag_i_unchecked(ins_t ins);
    return (zimt_checked_access(ins) != 5'd31) && zimt_mstatus_mtag_i(ins) && (ins.current.insn[19:15] != 5'd2) &&
           (ins.current.rs1_val[63:57] != 7'd0) && (zimt_exception(ins) == 8'h00);
endfunction

// The MT_MODE of the effective privilege mode of a load or store with mstatus.MPRV = 1 and MPV = 1: henvcfg.MT_MODE
// for MPP = S (VS-mode), senvcfg.MT_MODE for MPP = U (VU-mode)
function automatic logic [1:0] zimt_mprv_v_mt(ins_t ins);
    logic [XLEN-1:0] mstatus = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATUS);
    return 2'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, mstatus[11] ? CSR_HENVCFG : CSR_SENVCFG) >> 34);
endfunction

// The 4 KiB pages of the S-mode tests with Sv39 and PTE.MTAG (Zimt_S_checktag; Zimt.py MTAG_PAGES), by their slot
// from this virtual page number, and the data pages again behind a level-1 non-leaf PTE with PTE.MTAG, 1024 pages up
`define ZIMT_MTAG_VPN 27'h140820

// The PTE.MTAG page of a virtual address: 1 a tagged-data page (PTE.MTAG = 1, X = 0), 2 a page without PTE.MTAG, 3 a
// user tagged-data page, 4 a page with PTE.MTAG = 1 and X = 1 (a tagcheck-exempt code page), 5 a data page behind the
// non-leaf PTE with PTE.MTAG, 6 a tagged-data page before an unmapped page, 7 a user page without PTE.MTAG; 0 for any
// other address
function automatic logic [2:0] zimt_mtag_page(logic [63:0] va);
    logic [26:0] slot = va[38:12] - `ZIMT_MTAG_VPN;
    case (slot)
        27'd0, 27'd3:                                   return 3'd1;
        27'd1:                                          return 3'd2;
        27'd2:                                          return 3'd3;
        27'd4:                                          return 3'd4;
        27'd6:                                          return 3'd6;
        27'd14:                                         return 3'd7;
        27'h400, 27'h401, 27'h402, 27'h403, 27'h404:    return 3'd5;
        default:                                        return 3'd0;
    endcase
endfunction

// The address of the last byte of a 32-bit load or store (zimt_checked_access below 20), whose size is in funct3[1:0]
function automatic logic [63:0] zimt_last_byte(ins_t ins);
    return ins.current.virt_adr_d + (64'd1 << ins.current.insn[13:12]) - 64'd1;
endfunction

// The code page of an instruction with first-stage paging (Zimt_S_checktag): 1 a tagcheck-exempt code page
// (PTE.MTAG = 1, X = 1), 2 a code page without PTE.MTAG, 3 a 32-bit instruction over a tagcheck-exempt code page and
// one without PTE.MTAG, 4 one over two tagcheck-exempt code pages, 5 an execute-only tagcheck-exempt code page; 0 for
// any other instruction
function automatic logic [2:0] zimt_code_page(ins_t ins);
    logic [26:0] slot = ins.current.pc_rdata[38:12] - `ZIMT_MTAG_VPN;
    logic straddle = (ins.current.pc_rdata[11:0] == 12'hFFE) && (ins.current.insn[1:0] == 2'b11);
    if (zimt_atp_mode(ins, CSR_SATP) == 4'd0) return 3'd0;
    case (slot)
        27'd8:   return straddle ? 3'd3 : 3'd1;
        27'd10:  return straddle ? 3'd4 : 3'd1;
        27'd12:  return 3'd2;
        27'd13:  return 3'd5;
        default: return 3'd0;
    endcase
endfunction

// A 32-bit load or store with first-stage paging (satp not Bare) of one page of zimt_mtag_page, not from a code page
// of zimt_code_page: that page; 0 otherwise
function automatic logic [2:0] zimt_mtag_single(ins_t ins);
    logic [63:0] last = zimt_last_byte(ins);
    if ((zimt_checked_access(ins) >= 5'd20) || (zimt_atp_mode(ins, CSR_SATP) == 4'd0)) return 3'd0;
    if ((ins.current.virt_adr_d[38:12] != last[38:12]) || (zimt_code_page(ins) != 3'd0)) return 3'd0;
    return zimt_mtag_page(ins.current.virt_adr_d);
endfunction

// LR/SC or an AMO (zimt_regular_access 1 to 4) at an address that is not aligned to its width
function automatic logic zimt_regular_misaligned(ins_t ins);
    logic [3:0] access = zimt_regular_access(ins);
    if (access inside {[4'd1:4'd3]}) return ins.current.virt_adr_d[2:0] != 3'd0;
    if (access == 4'd4)              return ins.current.virt_adr_d[1:0] != 2'd0;
    return 1'b0;
endfunction

// LR/SC, an AMO or cbo.zero (zimt_regular_access 1 to 5) with first-stage paging (satp not Bare): the page of
// zimt_mtag_page of its address; 0 otherwise
function automatic logic [2:0] zimt_regular_page(ins_t ins);
    if (!(zimt_regular_access(ins) inside {[4'd1:4'd5]}) || (zimt_atp_mode(ins, CSR_SATP) == 4'd0)) return 3'd0;
    return zimt_mtag_page(ins.current.virt_adr_d);
endfunction

// A 32-bit load or store with first-stage paging over two pages of zimt_mtag_page: 1 a tagged-data page and a page
// without PTE.MTAG, 2 a user tagged-data page and a tagged-data page, 3 a page without PTE.MTAG and a user tagged-data
// page, 4 the tags page (slot 5, without PTE.MTAG) and the tagged-data page after it; 0 otherwise
function automatic logic [2:0] zimt_mtag_straddle(ins_t ins);
    logic [63:0] last = zimt_last_byte(ins);
    if ((zimt_checked_access(ins) >= 5'd20) || (zimt_atp_mode(ins, CSR_SATP) == 4'd0)) return 3'd0;
    if (ins.current.virt_adr_d[38:12] == last[38:12]) return 3'd0;
    if ((ins.current.virt_adr_d[38:12] == `ZIMT_MTAG_VPN + 27'd5) && (zimt_mtag_page(last) == 3'd6)) return 3'd4;
    case ({zimt_mtag_page(ins.current.virt_adr_d), zimt_mtag_page(last)})
        {3'd1, 3'd2}: return 3'd1;
        {3'd3, 3'd1}: return 3'd2;
        {3'd2, 3'd3}: return 3'd3;
        default:      return 3'd0;
    endcase
endfunction

// The VS-stage tagged-data page of the two-stage tests (Zimt_H_checktag; Zimt.py VS_MTAG_VA), and the guest physical
// page whose G-stage leaf PTE has PTE.MTAG (Zimt.py G_MTAG_GPA)
`define ZIMT_VS_MTAG_VPN 27'h140803
`define ZIMT_G_MTAG_GPN  29'h2C0803

// hstatus before the instruction, and its SPVP (bit 8) and MTAG_I (bit 10)
function automatic logic [63:0] zimt_hstatus(ins_t ins);
    return 64'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_HSTATUS));
endfunction
function automatic bit zimt_spvp(ins_t ins);
    return 1'(zimt_hstatus(ins) >> 8);
endfunction
function automatic bit zimt_hstatus_mtag_i(ins_t ins);
    return 1'(zimt_hstatus(ins) >> 10);
endfunction

// HLV, HSV and HLVX: 1 hlv.d, 2 hsv.d, 3 hlv.wu, 4 hlvx.wu; 0 for any other instruction
function automatic logic [2:0] zimt_hlsv(ins_t ins);
    logic [31:0] insn = ins.current.insn;
    if (insn ==? HLV_D)   return 3'd1;
    if (insn ==? HSV_D)   return 3'd2;
    if (insn ==? HLV_WU)  return 3'd3;
    if (insn ==? HLVX_WU) return 3'd4;
    return 3'd0;
endfunction

// The MT_MODE of the guest mode of HLV and HSV: henvcfg.MT_MODE with hstatus.SPVP = 1 (VS-mode); with SPVP = 0
// (VU-mode) hstatus.VUMT_MODE in U-mode (HU-mode), senvcfg.MT_MODE otherwise
function automatic logic [1:0] zimt_hlsv_mt_mode(ins_t ins);
    logic [63:0] hstatus = zimt_hstatus(ins);
    if (hstatus[8]) return 2'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_HENVCFG) >> 34);
    if (ins.prev.mode == 2'b00) return hstatus[51:50];
    return 2'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_SENVCFG) >> 34);
endfunction

// HLV and HSV with hstatus.SPVP = 0 (VU-mode) and MTAG_I = 0: {senvcfg.MT_MODE != 00, hstatus.VUMT_MODE != 00, whether
// they raised a software-check exception, whether they raised none}
function automatic logic [3:0] zimt_hlsv_vu_fields(ins_t ins);
    logic [63:0] hstatus = zimt_hstatus(ins);
    logic [1:0]  senv_mt = 2'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_SENVCFG) >> 34);
    return {senv_mt != 2'b00, hstatus[51:50] != 2'b00, zimt_exception(ins) == 8'h52, zimt_exception(ins) == 8'h00};
endfunction

// The guest pages after the VS-stage tagged-data page (Zimt.py VS_PLAIN_VA to VS_NORMAL_CODE_VA): a page without
// PTE.MTAG, a user tagged-data page, a user page without PTE.MTAG, and the VS-stage code pages, tagcheck-exempt and
// without PTE.MTAG
`define ZIMT_VS_PLAIN_VPN       27'h140804
`define ZIMT_VS_USER_MTAG_VPN   27'h140805
`define ZIMT_VS_USER_VPN        27'h140806
`define ZIMT_VS_EXEMPT_CODE_VPN 27'h140809
`define ZIMT_VS_NORMAL_CODE_VPN 27'h14080A

// hlv.d or hsv.d with first-stage paging (vsatp not Bare) of the guest pages: 1 of the VS-stage tagged-data page, 2 of
// the page without PTE.MTAG after it, 3 of the user tagged-data page, 4 over the tagged-data page and the page after
// it, 5 over the tag page before it (without PTE.MTAG) and the tagged-data page; 0 otherwise
function automatic logic [2:0] zimt_hlsv_page(ins_t ins);
    logic [63:0] va = ins.current.virt_adr_d;
    logic [63:0] last = va + 64'd7;
    if (!(zimt_hlsv(ins) inside {3'd1, 3'd2}) || (zimt_atp_mode(ins, CSR_VSATP) == 4'd0)) return 3'd0;
    if ((va[38:12] == `ZIMT_VS_MTAG_VPN) && (last[38:12] == `ZIMT_VS_PLAIN_VPN)) return 3'd4;
    if ((va[38:12] == `ZIMT_VS_MTAG_VPN - 27'd1) && (last[38:12] == `ZIMT_VS_MTAG_VPN)) return 3'd5;
    if (va[38:12] != last[38:12]) return 3'd0;
    if (va[38:12] == `ZIMT_VS_MTAG_VPN) return 3'd1;
    if (va[38:12] == `ZIMT_VS_PLAIN_VPN) return 3'd2;
    if (va[38:12] == `ZIMT_VS_USER_MTAG_VPN) return 3'd3;
    return 3'd0;
endfunction

// The VS-stage code page of an instruction with first-stage paging (vsatp not Bare): 1 the tagcheck-exempt one, 2 the
// one without PTE.MTAG; 0 for any other instruction
function automatic logic [1:0] zimt_vs_code_page(ins_t ins);
    if (zimt_atp_mode(ins, CSR_VSATP) == 4'd0) return 2'd0;
    if (ins.current.pc_rdata[38:12] == `ZIMT_VS_EXEMPT_CODE_VPN) return 2'd1;
    if (ins.current.pc_rdata[38:12] == `ZIMT_VS_NORMAL_CODE_VPN) return 2'd2;
    return 2'd0;
endfunction

// A 32-bit load or store with first-stage paging (vsatp not Bare) of one user guest page: 1 the user tagged-data page,
// 2 the user page without PTE.MTAG; 0 otherwise
function automatic logic [1:0] zimt_vs_user_page(ins_t ins);
    logic [63:0] last = zimt_last_byte(ins);
    if ((zimt_checked_access(ins) >= 5'd20) || (zimt_atp_mode(ins, CSR_VSATP) == 4'd0)) return 2'd0;
    if (ins.current.virt_adr_d[38:12] != last[38:12]) return 2'd0;
    if (ins.current.virt_adr_d[38:12] == `ZIMT_VS_USER_MTAG_VPN) return 2'd1;
    if (ins.current.virt_adr_d[38:12] == `ZIMT_VS_USER_VPN) return 2'd2;
    return 2'd0;
endfunction

// A 32-bit load or store with first-stage paging (satp not Bare) over the tagged-data page before an unmapped page
// (zimt_mtag_page 6) and that page
function automatic bit zimt_straddle_unmapped(ins_t ins);
    logic [63:0] last = zimt_last_byte(ins);
    return (zimt_checked_access(ins) < 5'd20) && (zimt_atp_mode(ins, CSR_SATP) != 4'd0) &&
           (zimt_mtag_page(ins.current.virt_adr_d) == 3'd6) && (ins.current.virt_adr_d[38:12] != last[38:12]);
endfunction

// senvcfg.MT_MODE before the instruction: the MT_MODE of U-mode and VU-mode
function automatic logic [1:0] zimt_senvcfg_mt(ins_t ins);
    return 2'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_SENVCFG) >> 34);
endfunction

// The GVA bit that a trap of the instruction wrote: hstatus.GVA for a trap to HS-mode, mstatus.GVA for one to M-mode;
// 0 otherwise
function automatic bit zimt_trap_gva(ins_t ins);
    if (!ins.current.trap || ins.current.csr_wb[CSR_VSCAUSE]) return 1'b0;
    if (ins.current.csr_wb[CSR_SCAUSE]) return 1'(get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, CSR_HSTATUS) >> 6);
    return 1'(get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, CSR_MSTATUS) >> 38);
endfunction

// A trap to HS-mode that writes the pseudoinstruction of an implicit read for VS-stage address translation (RV64:
// 0x3000) to htinst, and the hstatus.MTAG_I after a trap to HS-mode
function automatic bit zimt_trap_vs_pte_read(ins_t ins);
    if (!ins.current.trap || !ins.current.csr_wb[CSR_SCAUSE]) return 1'b0;
    return get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, CSR_HTINST) == 'h3000;
endfunction
function automatic bit zimt_trap_hstatus_mtag_i(ins_t ins);
    if (!ins.current.trap || !ins.current.csr_wb[CSR_SCAUSE]) return 1'b0;
    return 1'(get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, CSR_HSTATUS) >> 10);
endfunction

// The xtval of the trap that the instruction raised, from the mode that took it (as zimt_exception)
function automatic logic [63:0] zimt_trap_tval(ins_t ins);
    logic [11:0] tval_csr;
    if (ins.current.csr_wb[CSR_VSCAUSE])     tval_csr = CSR_VSTVAL;
    else if (ins.current.csr_wb[CSR_SCAUSE]) tval_csr = CSR_STVAL;
    else                                     tval_csr = CSR_MTVAL;
    return 64'(get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, tval_csr));
endfunction

// The privilege mode {V, mode} whose VITT range protects an instruction: the effective privilege mode of a load or store
// (HLV and HSV, and HLVX, which it does not protect: their guest mode, with hstatus.SPVP; M-mode with mstatus.MPRV = 1:
// MPP and MPV), or the privilege mode of a settag
function automatic logic [2:0] zimt_vitt_mode(ins_t ins);
    logic [XLEN-1:0] mstatus = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATUS);
    if (zimt_hlsv(ins) != 3'd0) return {2'b10, zimt_spvp(ins)};
    if ((ins.prev.mode == 2'b11) && mstatus[17] && !zimt_is_settag(ins))
        return {mstatus[39] && (mstatus[12:11] != 2'b11), mstatus[12:11]};
    return {ins.prev.mode_virt, ins.prev.mode};
endfunction

// Protection of tag storage (Svatag). The VITT range of the mode of an instruction (zimt_vitt_mode), with Sv39
// translation and memory tagging enabled for it (HLV and HSV: zimt_hlsv_mt_mode): {1, 8-bit tags, its first byte}. It
// holds the tags of the mode's virtual addresses: from svittu (vsvittu) for U-mode (VU-mode), and svitts (vsvitts) +
// (2^64 - 2^38) >> 5 with 4-bit tags or >> 4 with 8-bit tags for S-mode (VS-mode), 2^33 or 2^34 bytes. 0 without one:
// M-mode, Bare translation (implementation-defined bounds), or memory tagging disabled. With disabled, instead the
// range that 4-bit tags would give with memory tagging disabled in the mode, which protects nothing, and 0 with it
// enabled.
function automatic logic [65:0] zimt_vitt_range_of(ins_t ins, logic disabled);
    logic [2:0]  vmode = zimt_vitt_mode(ins);
    logic [1:0]  mode  = vmode[1:0];
    logic        virt  = vmode[2];
    logic [1:0]  mt;
    logic [63:0] base;
    if ((mode == 2'b11) || (zimt_atp_mode(ins, virt ? CSR_VSATP : CSR_SATP) != 4'd8)) return '0;
    if (zimt_hlsv(ins) != 3'd0) mt = zimt_hlsv_mt_mode(ins);
    else mt = 2'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE,
                             (mode == 2'b00) ? CSR_SENVCFG : (virt ? CSR_HENVCFG : CSR_MENVCFG)) >> 34);
    if (disabled) begin
        if (mt[1]) return '0;
        mt = 2'b10;
    end
    if (!mt[1]) return '0;
    base = 64'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE,
                           (virt ? 12'h6C2 : 12'h5C2) | {11'b0, mode == 2'b00}));
    if (mode != 2'b00) base = base + (mt[0] ? 64'h0FFF_FFFC_0000_0000 : 64'h07FF_FFFE_0000_0000);
    return {1'b1, mt[0], base};
endfunction

function automatic logic [65:0] zimt_vitt_range(ins_t ins);
    return zimt_vitt_range_of(ins, 1'b0);
endfunction

// An address of an instruction with a VITT range (zimt_vitt_range) as pointer masking transforms it: the pointer
// masking of its mode (zimt_vitt_mode; PMM of senvcfg for U-mode and VU-mode, menvcfg for S-mode, henvcfg for
// VS-mode, and hstatus.HUPMM for HLV and HSV in HU-mode) ignores its upper PMLEN bits (7 with PMM = 10, 16 with 11),
// which address translation sign-extends
function automatic logic [63:0] zimt_vitt_masked(ins_t ins, logic [63:0] addr);
    logic [2:0] vmode = zimt_vitt_mode(ins);
    logic [1:0] pmm;
    if (zimt_hlsv(ins) == 3'd4) return addr;  // HLVX, which pointer masking does not apply to
    if ((zimt_hlsv(ins) inside {3'd1, 3'd2, 3'd3}) && !vmode[0] && (ins.prev.mode == 2'b00))
        pmm = zimt_hstatus(ins)[49:48];
    else
        pmm = 2'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE,
                             (vmode[1:0] == 2'b00) ? CSR_SENVCFG : (vmode[2] ? CSR_HENVCFG : CSR_MENVCFG)) >> 32);
    case (pmm)
        2'b10:   return {{7{addr[56]}}, addr[56:0]};
        2'b11:   return {{16{addr[47]}}, addr[47:0]};
        default: return addr;
    endcase
endfunction

// The page of byte address addr in a VITT range (zimt_vitt_range): 1 its first page, 2 its last page, 3 another of its
// pages, 4 the page before it, 5 the page after it; 0 otherwise
function automatic logic [2:0] zimt_vitt_page(logic [65:0] range, logic [63:0] addr);
    logic [63:0] offset = addr - range[63:0];
    logic [63:0] size   = range[64] ? 64'h4_0000_0000 : 64'h2_0000_0000;
    if (!range[65])                          return 3'd0;
    if (offset < 64'h1000)                   return 3'd1;
    if (offset < size - 64'h1000)            return 3'd3;
    if (offset < size)                       return 3'd2;
    if (offset >= 64'hFFFF_FFFF_FFFF_F000)   return 3'd4;
    if (offset - size < 64'h1000)            return 3'd5;
    return 3'd0;
endfunction

// The instructions of the protection of tag storage tests (Zimt.py _s_vitt_tests, _h_mprv_vitt_tests): 1 ld (12 with
// sp as the base register), 2 sd, 3 lr.d, 4 sc.d, 5 amoadd.d, 6 cbo.zero, 7 settag, 8 vle64.v, 9 vse64.v, 10 hlv.d,
// 11 hsv.d, 13 hlvx.wu (not a regular access); 0 for any other instruction
function automatic logic [3:0] zimt_vitt_kind(ins_t ins);
    logic [31:0] insn = ins.current.insn;
    if ((insn ==? LD) && (insn[19:15] == 5'd2)) return 4'd12;
    if (insn ==? LD)         return 4'd1;
    if (insn ==? SD)         return 4'd2;
    if (insn ==? LR_D)       return 4'd3;
    if (insn ==? SC_D)       return 4'd4;
    if (insn ==? AMOADD_D)   return 4'd5;
    if (insn ==? CBO_ZERO)   return 4'd6;
    if (zimt_is_settag(ins)) return 4'd7;
    if (insn ==? VLE64_V)    return 4'd8;
    if (insn ==? VSE64_V)    return 4'd9;
    if (insn ==? HLV_D)      return 4'd10;
    if (insn ==? HSV_D)      return 4'd11;
    if (insn ==? HLVX_WU)    return 4'd13;
    return 4'd0;
endfunction

// An instruction of zimt_vitt_kind in the VITT range of its mode (zimt_vitt_range): {its kind, the page of its bytes
// (zimt_vitt_page; 6 from the page before the range into its first page, 7 from its last page into the page after
// it), its outcome}. Its bytes: 8 from its address (that of rs1, plus the offset of ld and sd, as pointer masking
// transforms it, zimt_vitt_masked; element 0 of vle64.v and vse64.v), the cache block of cbo.zero, the chunks of
// settag. Its outcome: 1 the access fault of its kind (a load access fault for ld, lr.d, vle64.v and hlv.d, a
// store/AMO access fault for the others) with the address of its first byte in the range (the masked rs1 for cbo.zero
// and settag), 2 a page fault with its address, 3 the exception of its tag check (a page fault with another address,
// of a tag access, or a software-check exception), 0 none. 0 for another instruction or outcome, or without a VITT
// range.
function automatic logic [8:0] zimt_vitt_of(ins_t ins, logic disabled);
    logic [3:0]  kind  = zimt_vitt_kind(ins);
    logic [65:0] range = zimt_vitt_range_of(ins, disabled);
    logic [31:0] insn  = ins.current.insn;
    logic [7:0]  exc   = zimt_exception(ins);
    logic [63:0] rs1, first, last, reported, tval;
    logic [2:0]  page, first_page, last_page;
    logic [1:0]  outcome;
    if ((kind == 4'd0) || !range[65]) return 9'h000;
    rs1 = zimt_vitt_masked(ins, ins.current.rs1_val);
    case (kind)
        4'd1, 4'd12: first = zimt_vitt_masked(ins, ins.current.rs1_val + {{52{insn[31]}}, insn[31:20]});
        4'd2:        first = zimt_vitt_masked(ins, ins.current.rs1_val + {{52{insn[31]}}, insn[31:25], insn[11:7]});
        4'd6:        first = rs1 & ~(`ZIMT_CBO_BLOCK_BYTES - 64'd1);
        4'd7:        first = rs1 & ~64'hF;
        default:     first = rs1;
    endcase
    last = first + ((kind == 4'd6) ? (`ZIMT_CBO_BLOCK_BYTES - 64'd1) : (kind == 4'd7) ? {56'd0, insn[23:20], 4'hF} : 64'd7);
    first_page = zimt_vitt_page(range, first);
    last_page  = zimt_vitt_page(range, last);
    if (first_page == last_page)                        page = first_page;
    else if ((first_page == 3'd4) && (last_page == 3'd1)) page = 3'd6;
    else if ((first_page == 3'd2) && (last_page == 3'd5)) page = 3'd7;
    else                                                return 9'h000;
    if (page == 3'd0) return 9'h000;
    reported = (kind inside {4'd6, 4'd7}) ? rs1 : (page == 3'd6) ? range[63:0] : first;
    tval     = zimt_trap_tval(ins);
    if (exc == 8'h00)                                                                   outcome = 2'd0;
    else if ((exc == ((kind inside {4'd1, 4'd3, 4'd8, 4'd10, 4'd12}) ? 8'h45 : 8'h47)) && (tval == reported))
                                                                                        outcome = 2'd1;
    else if ((exc inside {8'h4D, 8'h4F}) && (tval == first))                           outcome = 2'd2;
    else if (exc inside {8'h4D, 8'h4F, 8'h52})                                         outcome = 2'd3;
    else                                                                                return 9'h000;
    return {kind, page, outcome};
endfunction

function automatic logic [8:0] zimt_vitt(ins_t ins);
    return zimt_vitt_of(ins, 1'b0);
endfunction

// zimt_vitt with memory tagging disabled in the mode, in the range that 4-bit tags would give (cp_vitt_mt_disabled)
function automatic logic [8:0] zimt_vitt_mt_disabled(ins_t ins);
    return zimt_vitt_of(ins, 1'b1);
endfunction

// Svukte, which Svatag depends on: ld, checktag, settag and hlv.d (kind 1, 2, 3 and 4) whose effective privilege mode
// (zimt_vitt_mode) is U-mode or VU-mode, with Sv39 and memory tagging enabled for it (zimt_hlsv_mt_mode for hlv.d), so
// that Svukte qualifies their tag accesses: {kind, bit 63 of the address (pointer-masked, zimt_vitt_masked),
// hstatus.HUKTE (for hlv.d), senvcfg.UKTE, bit 63 of the tag table base of the mode (svittu, vsvittu), outcome}. The
// outcome: 1 the page fault of the tag access (a load page fault, a store/AMO page fault for settag) at the tag address
// of the address, the base + (address >> 5) with 4-bit tags and + (address >> 4) with 8-bit ones; 2 a load page fault
// at the address; 0 none; 3 another one. 0 for another instruction.
function automatic logic [8:0] zimt_svukte_tag(ins_t ins);
    logic [31:0]     insn  = ins.current.insn;
    logic [2:0]      vmode = zimt_vitt_mode(ins);
    logic [XLEN-1:0] senvcfg;
    logic [2:0]      kind;
    logic [1:0]      mt, outcome;
    logic            hukte;
    logic [63:0]     addr, base, tag_va, tval;
    logic [7:0]      exc;
    if (insn ==? LD)                kind = 3'd1;
    else if (zimt_is_checktag(ins)) kind = 3'd2;
    else if (zimt_is_settag(ins))   kind = 3'd3;
    else if (insn ==? HLV_D)        kind = 3'd4;
    else                            return 9'h000;
    if ((vmode[1:0] != 2'b00) || (zimt_atp_mode(ins, vmode[2] ? CSR_VSATP : CSR_SATP) != 4'd8)) return 9'h000;
    senvcfg = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_SENVCFG);
    mt      = (kind == 3'd4) ? zimt_hlsv_mt_mode(ins) : 2'(senvcfg >> 34);
    if (!mt[1]) return 9'h000;
    hukte  = (kind == 3'd4) && 1'(zimt_hstatus(ins) >> 24);
    addr   = zimt_vitt_masked(ins, ins.current.rs1_val + ((kind == 3'd1) ? {{52{insn[31]}}, insn[31:20]} : 64'd0));
    base   = 64'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, vmode[2] ? 12'h6C3 : 12'h5C3));
    tag_va = base + (mt[0] ? (addr >> 4) : (addr >> 5));
    exc    = zimt_exception(ins);
    tval   = zimt_trap_tval(ins);
    if (exc == 8'h00)                                                    outcome = 2'd0;
    else if ((exc == ((kind == 3'd3) ? 8'h4F : 8'h4D)) && (tval == tag_va)) outcome = 2'd1;
    else if ((exc == 8'h4D) && (tval == addr))                          outcome = 2'd2;
    else                                                                 outcome = 2'd3;
    return {kind, addr[63], hukte, senvcfg[8], base[63], outcome};
endfunction

// Sdtrig and the implicit tag checks: ld, sd, lr.d, sc.d, amoadd.d, cbo.zero, vle64.v and vse64.v (kind 1-6, 8 and 9
// of zimt_vitt_kind), vlse64.v (10), vluxei64.v (11) and vle64ff.v (12) (zimt_trigger_kind) in M-mode with
// mstatus.MPRV = 1 and MPP = S, and S-mode's memory tagging enabled (menvcfg.MT_MODE,
// svitts), while the selected trigger is an mcontrol6 trigger of M-mode (m = 1) with the breakpoint action that
// matches loads or stores with tdata2 the address of the access (pointer-masked, zimt_vitt_masked; the block base for
// cbo.zero, element 0 for vle64.v) or the tag byte of the chunk at that address, svitts + (address >> 5) with 4-bit
// tags and + (address >> 4) with 8-bit ones: {kind, where tdata2 points (1 the address, 2 the tag byte), outcome}. The
// outcome: 1 a breakpoint exception (cause 3) with xtval = the address (0 on a hart that does not report it, without
// REPORT_VA_IN_MTVAL_ON_BREAKPOINT), 2 a software-check exception, 0 none, 3 another one. 0 for another instruction
// or trigger. The test's cbo.zero goes through the 256-byte aligned base of its block, which every compare option of
// the Debug spec for cache operations gives for blocks of up to 256 bytes.
function automatic logic [3:0] zimt_trigger_kind(ins_t ins);
    logic [3:0]  kind = zimt_vitt_kind(ins);
    logic [31:0] insn = ins.current.insn;
    if (kind inside {4'd1, 4'd2, 4'd3, 4'd4, 4'd5, 4'd6, 4'd8, 4'd9}) return kind;
    if (insn ==? VLSE64_V)   return 4'd10;
    if (insn ==? VLUXEI64_V) return 4'd11;
    if (insn ==? VLE64FF_V)  return 4'd12;
    return 4'd0;
endfunction

// Whether tdata1 encodes an M-mode mcontrol6 address-equal breakpoint trigger (type=6, select=0, size=0, action=0,
// chain=0, match=0, m=1)
function automatic bit zimt_is_mcontrol6_addr(logic [XLEN-1:0] tdata1);
    return (tdata1[XLEN-1:XLEN-4] == 4'd6) && !tdata1[21] && (tdata1[18:16] == 3'd0) && (tdata1[15:12] == 4'd0) &&
           !tdata1[11] && (tdata1[10:7] == 4'd0) && tdata1[6];
endfunction

function automatic logic [7:0] zimt_trigger(ins_t ins);
    logic [3:0]      kind = zimt_trigger_kind(ins);
    logic [31:0]     insn = ins.current.insn;
    logic [XLEN-1:0] tdata1, tdata2, menvcfg;
    logic [63:0]     addr, tag_va;
    logic [1:0]      mt, where, outcome;
    logic [7:0]      exc;
    if ((kind == 4'd0) || (ins.prev.mode != 2'b11) || (zimt_mprv_mpp(ins) != 4'b1001)) return 8'h00;
    tdata1 = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_TDATA1);
    if (!zimt_is_mcontrol6_addr(tdata1) || (tdata1[1:0] == 2'b00))
        return 8'h00;
    menvcfg = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MENVCFG);
    mt      = menvcfg[35:34];
    if (!mt[1]) return 8'h00;
    case (kind)
        4'd1:    addr = zimt_vitt_masked(ins, ins.current.rs1_val + {{52{insn[31]}}, insn[31:20]});
        4'd2:    addr = zimt_vitt_masked(ins, ins.current.rs1_val + {{52{insn[31]}}, insn[31:25], insn[11:7]});
        4'd6:    addr = zimt_vitt_masked(ins, ins.current.rs1_val) & ~(`ZIMT_CBO_BLOCK_BYTES - 64'd1);
        default: addr = zimt_vitt_masked(ins, ins.current.rs1_val);
    endcase
    tag_va = 64'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, 12'h5C2)) + (mt[0] ? (addr >> 4) : (addr >> 5));
    tdata2 = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_TDATA2);
    if (64'(tdata2) == addr)        where = 2'd1;
    else if (64'(tdata2) == tag_va) where = 2'd2;
    else                            return 8'h00;
    exc = zimt_exception(ins);
    if (exc == 8'h00)                                                                  outcome = 2'd0;
`ifdef UDB_REPORT_VA_IN_MTVAL_ON_BREAKPOINT
    else if ((exc == 8'h43) && (zimt_trap_tval(ins) == ((where == 2'd2) ? tag_va : addr))) outcome = 2'd1;
`else
    else if ((exc == 8'h43) && (zimt_trap_tval(ins) == 64'd0))                         outcome = 2'd1;
`endif
    else if (exc == 8'h52)                                                             outcome = 2'd2;
    else                                                                               outcome = 2'd3;
    return {kind, where, outcome};
endfunction

// The load (1) and store (2) bits of the trigger of an access that zimt_trigger classifies, 0 for another one
function automatic logic [1:0] zimt_trigger_xsl(ins_t ins);
    if (zimt_trigger(ins) == 8'h00) return 2'd0;
    return 2'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_TDATA1));
endfunction

// Unchecked loads under a load address trigger on mc_tag_va (issue #142): 1 ld with mstatus.MTAG_I = 1, 2 ld with sp
// as rs1; both perform no load tag and raise no exception
function automatic logic [1:0] zimt_trigger_unchecked(ins_t ins);
    logic [31:0]     insn = ins.current.insn;
    logic [XLEN-1:0] tdata1, tdata2, menvcfg;
    logic [63:0]     addr, tag_va;
    logic [1:0]      mt;
    if ((insn !=? LD) || (ins.prev.mode != 2'b11) || (zimt_mprv_mpp(ins) != 4'b1001)) return 2'd0;
    if (zimt_exception(ins) != 8'h00) return 2'd0;
    tdata1 = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_TDATA1);
    if (!zimt_is_mcontrol6_addr(tdata1) || (tdata1[1:0] != 2'b01))
        return 2'd0;
    menvcfg = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MENVCFG);
    mt      = menvcfg[35:34];
    if (!mt[1]) return 2'd0;
    addr   = zimt_vitt_masked(ins, ins.current.rs1_val + {{52{insn[31]}}, insn[31:20]});
    tag_va = 64'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, 12'h5C2)) + (mt[0] ? (addr >> 4) : (addr >> 5));
    tdata2 = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_TDATA2);
    if (64'(tdata2) != tag_va) return 2'd0;
    if (insn[19:15] == 5'd2) return 2'd2;
    if (zimt_mstatus_mtag_i(ins)) return 2'd1;
    return 2'd0;
endfunction

// Fault-only-first vle64ff.v with a load trigger on element 1's tag byte (tag_va + 1, distinct from element 0's):
// takes breakpoint (cause 3, mtval = tag_va + 1) with vstart = 1 and vl = 2 unmodified
function automatic bit zimt_trigger_vleff_elem1(ins_t ins);
    logic [31:0]     insn = ins.current.insn;
    logic [XLEN-1:0] tdata1, tdata2, menvcfg;
    logic [63:0]     addr, tag_va1;
    logic [1:0]      mt;
    if ((insn !=? VLE64FF_V) || (insn[31:29] != 3'd0) || (ins.prev.mode != 2'b11) || (zimt_mprv_mpp(ins) != 4'b1001))
        return 1'b0;
    tdata1 = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_TDATA1);
    if (!zimt_is_mcontrol6_addr(tdata1) || (tdata1[1:0] != 2'b01))
        return 1'b0;
    menvcfg = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MENVCFG);
    mt      = menvcfg[35:34];
    if (!mt[1]) return 1'b0;
    addr    = zimt_vitt_masked(ins, ins.current.rs1_val);
    tag_va1 = 64'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, 12'h5C2)) +
              (mt[0] ? ((addr + 64'd8) >> 4) : ((addr + 64'd8) >> 5));
    tdata2  = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_TDATA2);
    if (64'(tdata2) != tag_va1) return 1'b0;
    if (zimt_exception(ins) != 8'h43) return 1'b0;
`ifdef UDB_REPORT_VA_IN_MTVAL_ON_BREAKPOINT
    if (zimt_trap_tval(ins) != tag_va1) return 1'b0;
`else
    if (zimt_trap_tval(ins) != 64'd0) return 1'b0;
`endif
    return (get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, CSR_VSTART) == 'd1) &&
           (get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, CSR_VL) == 'd2);
endfunction

// checktag (kind 1) and settag (kind 2) in M-mode (MPRV = 0) with mseccfg.MT_MODE enabled under an M-mode mcontrol6
// load (1) or store (2) address trigger on the chunk VA (where 1) or mc_tag_va (where 2) (issue #142 Q2: Option A):
// never match load or store triggers (no exception). Returns {kind, xsl, where}, or 0 otherwise.
function automatic logic [5:0] zimt_trigger_tag_op(ins_t ins);
    logic [1:0]      kind, mt, pmm, xsl, where;
    logic [XLEN-1:0] mseccfg, tdata1, tdata2;
    logic [63:0]     addr, tag_va;
    if ((ins.prev.mode != 2'b11) || get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATUS)[17]) return 6'd0;
    if (zimt_is_checktag(ins))    kind = 2'd1;
    else if (zimt_is_settag(ins)) kind = 2'd2;
    else                          return 6'd0;
    if (zimt_exception(ins) != 8'h00) return 6'd0;
    mseccfg = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSECCFG);
    mt      = mseccfg[35:34];
    pmm     = mseccfg[33:32];
    if (!mt[1]) return 6'd0;
    tdata1 = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_TDATA1);
    if (!zimt_is_mcontrol6_addr(tdata1)) return 6'd0;
    xsl = tdata1[1:0];
    if (!(xsl inside {2'b01, 2'b10})) return 6'd0;
    case (pmm)
        2'b10:   addr = {7'd0, ins.current.rs1_val[56:0]};
        2'b11:   addr = {16'd0, ins.current.rs1_val[47:0]};
        default: addr = ins.current.rs1_val;
    endcase
    addr   = addr & ~64'hF;
    tag_va = 64'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, 12'h7C4)) + (mt[0] ? (addr >> 4) : (addr >> 5));
    tdata2 = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_TDATA2);
    if (64'(tdata2) == addr)        where = 2'd1;
    else if (64'(tdata2) == tag_va) where = 2'd2;
    else                            return 6'd0;
    return {kind, xsl, where};
endfunction

// Non-CSR instruction classification for [mh]stateen0.MT gating (issue #141):
// 1 gentag, 2 addtag, 3 checktag, 4 settag, 5 ld (non-sp), 6 sd (non-sp), 7 ld (sp), 8 sd (sp); 0 otherwise
function automatic logic [3:0] zimt_stateen_instr(ins_t ins);
    logic [31:0] insn = ins.current.insn;
    if (zimt_is_gentag(ins))    return 4'd1;
    if (zimt_is_addtag(ins))    return 4'd2;
    if (zimt_is_checktag(ins))  return 4'd3;
    if (zimt_is_settag(ins))    return 4'd4;
    if (insn ==? LD)            return (insn[19:15] == 5'd2) ? 4'd7 : 4'd5;
    if (insn ==? SD)            return (insn[19:15] == 5'd2) ? 4'd8 : 4'd6;
    return 4'd0;
endfunction

// S-mode Sv39 stateen + VITT-range suppression test (Zimt_Sm_stateen_instr):
// verifies actual VITT-range membership via zimt_vitt_page(zimt_vitt_range(ins), va):
// 1 untagged page in first page of VITT range with mstateen0.MT=0 (no trap),
// 2 tagged-data page immediately before VITT range with mstateen0.MT=0 (illegal instruction),
// 3 untagged page in first page of VITT range with mstateen0.MT=1 (load access fault); 0 otherwise
function automatic logic [1:0] zimt_stateen_paged(ins_t ins);
    logic [31:0] insn = ins.current.insn;
    logic [63:0] va;
    logic [2:0]  vpage;
    logic        m_mt;
    logic [7:0]  exc;
    if ((ins.prev.mode != 2'b01) || ins.prev.mode_virt || (insn !=? LD) || (insn[19:15] == 5'd2)) return 2'd0;
    if ((zimt_atp_mode(ins, CSR_SATP) != 4'd8) || !zimt_mt_mode(ins)[1]) return 2'd0;
    va    = zimt_vitt_masked(ins, ins.current.rs1_val + {{52{insn[31]}}, insn[31:20]});
    vpage = zimt_vitt_page(zimt_vitt_range(ins), va);
    m_mt  = get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATEEN0)[53];
    exc   = zimt_exception(ins);
    if ((vpage == 3'd1) && (va[38:12] == 27'h140841) && !m_mt && (exc == 8'h00)) return 2'd1;
    if ((vpage == 3'd4) && (va[38:12] == 27'h140840) && !m_mt && (exc == 8'h42)) return 2'd2;
    if ((vpage == 3'd1) && (va[38:12] == 27'h140841) &&  m_mt && (exc == 8'h45)) return 2'd3;
    return 2'd0;
endfunction

// Fault-only-first vle64ff.v load-tag page fault in S-mode with Sv39 (issue #134):
// requires vl_before = 2, vstart_before = 0, vstart_after = 0, exact VA and tag_va in stval for element 0:
// 1 element 0 load-tag page fault (cause 13, stval = mc_tag_va, vl = 2 unchanged),
// 2 element 1 unmasked load-tag page fault (no trap, vl trimmed to 1),
// 3 element 1 masked-off over unmapped tag page (no trap, vl = 2 unchanged); 0 otherwise
function automatic logic [1:0] zimt_vleff_tag_fault(ins_t ins);
    logic [31:0] insn = ins.current.insn;
    logic [63:0] va, tag_va;
    logic [1:0]  mt;
    logic [7:0]  exc;
    if ((ins.prev.mode != 2'b01) || ins.prev.mode_virt || (insn !=? VLE64FF_V) || (insn[31:29] != 3'd0)) return 2'd0;
    mt = zimt_mt_mode(ins);
    if ((zimt_atp_mode(ins, CSR_SATP) != 4'd8) || !mt[1]) return 2'd0;
    if ((get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_VL) != 'd2) ||
        (get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_VSTART) != 'd0) ||
        (get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, CSR_VSTART) != 'd0))
        return 2'd0;
    va     = zimt_vitt_masked(ins, ins.current.rs1_val);
    tag_va = 64'(get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, 12'h5C2)) + (mt[0] ? (va >> 4) : (va >> 5));
    exc    = zimt_exception(ins);
    if ((va[38:0] == {`ZIMT_MTAG_VPN, 12'h000}) && (exc == 8'h4D) && (zimt_trap_tval(ins) == tag_va) &&
        (get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, CSR_VL) == 'd2))
        return 2'd1;
    if ((va[38:0] == {`ZIMT_MTAG_VPN - 27'd1, 12'hFF8}) && (exc == 8'h00)) begin
        if (insn[25] && (get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, CSR_VL) == 'd1))
            return 2'd2;
        if (!insn[25] && (get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, CSR_VL) == 'd2))
            return 2'd3;
    end
    return 2'd0;
endfunction

// The set and clear forms of a CSR access: 1 csrrs and 2 csrrc with rs1 != x0, 3 csrrwi, 4 csrrsi and 5 csrrci with
// uimm != 0; 0 for another instruction (csrrw, and csrrs/csrrc/csrrsi/csrrci that do not write)
function automatic logic [2:0] zimt_csr_form(ins_t ins);
    logic [31:0] insn = ins.current.insn;
    if (insn[6:0] != 7'b1110011) return 3'd0;
    case (insn[14:12])
        3'b010:  return (insn[19:15] != 5'd0) ? 3'd1 : 3'd0;
        3'b011:  return (insn[19:15] != 5'd0) ? 3'd2 : 3'd0;
        3'b101:  return 3'd3;
        3'b110:  return (insn[19:15] != 5'd0) ? 3'd4 : 3'd0;
        3'b111:  return (insn[19:15] != 5'd0) ? 3'd5 : 3'd0;
        default: return 3'd0;
    endcase
endfunction

// Sm tests are not part of a certificate without Sm (EXCLUDE_SM), so neither is their covergroup
`ifndef EXCLUDE_SM
covergroup Zimt_Sm_cg with function sample(ins_t ins);
    option.per_instance = 0;
    `include "general/RISCV_coverage_standard_coverpoints.svh"
    `include "general/Zimt_coverpoints.svh"

    // Memory tagging disabled (M-mode, mseccfg.MT_MODE = 00)
    cp_gentag_mt_disabled:        cross priv_mode_m, mt_disabled, gentag_rd;
    cp_addtag_mt_disabled_imm:    cross priv_mode_m, mt_disabled, addtag_imm;
    cp_addtag_mt_disabled_rd:     cross priv_mode_m, mt_disabled, addtag_rd;
    cp_addtag_mt_disabled_rs1:    cross priv_mode_m, mt_disabled, addtag_rs1;
    cp_addtag_mt_disabled_rd_rs1: cross priv_mode_m, mt_disabled, addtag_rd_rs1;
    cp_checktag_mt_disabled_imm:  cross priv_mode_m, mt_disabled, checktag_imm;
    cp_checktag_mt_disabled_rs1:  cross priv_mode_m, mt_disabled, checktag_rs1;
    cp_settag_mt_disabled_imm:    cross priv_mode_m, mt_disabled, settag_imm;
    cp_settag_mt_disabled_rs1:    cross priv_mode_m, mt_disabled, settag_rs1;
    cp_mop_rr_not_zimt:           cross priv_mode_m, mt_disabled, mop_rr_not_zimt;

    // CSRs written in M-mode: menvcfg.MT_MODE, menvmtagexclude and medeleg apply only to S/HS-mode (issue #143:
    // menvcfg.MT_MODE may be read-only zero on an M+U hart without S-mode)
    mt_mode_csr_m: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins mseccfg = {CSR_MSECCFG};
`ifdef S_SUPPORTED
        bins menvcfg = {CSR_MENVCFG};
`endif
    }
    mtagexclude0_csr_m: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins mmtagexclude0    = {12'h7C0};
`ifdef S_SUPPORTED
        bins menvmtagexclude0 = {12'h7C2};
`endif
    }
    mtagexclude1_csr_m: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins mmtagexclude1    = {12'h7C1};
`ifdef S_SUPPORTED
        bins menvmtagexclude1 = {12'h7C3};
`endif
    }
`ifdef S_SUPPORTED
    medeleg: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins medeleg = {CSR_MEDELEG};
    }
`endif
    mcause: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins mcause = {CSR_MCAUSE};
    }
    cp_mtagexclude_reset:  cross priv_mode_m, csrr, mtagexclude_csr;
    cp_mt_mode_warl:       cross priv_mode_m, csrrw, mt_mode_csr_m, mt_mode_before, mt_mode_written;
    cp_mtagexclude0_warl:  cross priv_mode_m, csrrw, mtagexclude0_csr_m, mtagexclude0_written;
    cp_mtagexclude1_write: cross priv_mode_m, csrrw, mtagexclude1_csr_m, mtagexclude1_written;
`ifdef S_SUPPORTED
    cp_swcheck_deleg:      cross priv_mode_m, csrs_csrc, medeleg, swcheck_bit;
`endif
    cp_swcheck_cause:      cross priv_mode_m, csrrw, mcause, swcheck_cause;
    // mstatus.MTAG_I: set and cleared, and not in sstatus
    cp_mtag_i_write:       cross priv_mode_m, csrs_csrc, mstatus_csr, mtag_i_m_written;
`ifdef S_SUPPORTED
    cp_mtag_i_view:        cross priv_mode_m, csrr, sstatus_csr, mtag_i_m_set;
`endif

    // Memory tagging enabled (mseccfg.MT_MODE = 10, or 11 with 7-bit tags), with no VITT range in M-mode
`ifdef ZIMT_NO_M_VITT_RANGE
`ifdef UDB_ZIMT_POINTER_TAG_WIDTH_7
    // gentag with 4-bit tags, with the exclusion mask bits above 15, which it ignores, all clear or not. Only with
    // 7-bit tags must a hart keep those bits.
    mask_high_clear: coverpoint (zimt_exclusion_mask(ins)[127:16] == '0) iff (zimt_is_gentag(ins)) {
        type_option.weight = 0;
        bins clear     = {1'b1};
        bins not_clear = {1'b0};
    }
    cp_gentag_mt_tag4_tag:         cross priv_mode_m, mt_tag4, gentag_tag4, mask_high_clear;
`else
    cp_gentag_mt_tag4_tag:         cross priv_mode_m, mt_tag4, gentag_tag4;
`endif
    cp_gentag_mt_several:          cross priv_mode_m, mt_enabled, gentag_several;
    cp_gentag_mt_tag4:             cross priv_mode_m, mt_tag4, gentag_rd;
    cp_addtag_mt_tag4_imm:         cross priv_mode_m, mt_tag4, addtag_imm;
    cp_addtag_mt_tag4_rd:          cross priv_mode_m, mt_tag4, addtag_rd;
    cp_addtag_mt_tag4_rs1:         cross priv_mode_m, mt_tag4, addtag_rs1;
    cp_addtag_mt_tag4_rd_rs1:      cross priv_mode_m, mt_tag4, addtag_rd_rs1;
    cp_addtag_mt_enabled:          cross priv_mode_m, mt_enabled, addtag_wrap;
    cp_mop_rr_not_zimt_mt_tag4:    cross priv_mode_m, mt_tag4, mop_rr_not_zimt;
`ifdef UDB_ZIMT_POINTER_TAG_WIDTH_7
    cp_gentag_mt_tag7_tag:         cross priv_mode_m, mt_tag7, gentag_tag7_low;
    cp_gentag_mt_tag7_high:        cross priv_mode_m, mt_tag7, gentag_tag7_high;
    cp_gentag_mt_tag7:             cross priv_mode_m, mt_tag7, gentag_rd;
    cp_addtag_mt_tag7_imm:         cross priv_mode_m, mt_tag7, addtag_imm;
    cp_addtag_mt_tag7_rd:          cross priv_mode_m, mt_tag7, addtag_rd;
    cp_addtag_mt_tag7_rs1:         cross priv_mode_m, mt_tag7, addtag_rs1;
    cp_addtag_mt_tag7_rd_rs1:      cross priv_mode_m, mt_tag7, addtag_rd_rs1;
    cp_mop_rr_not_zimt_mt_tag7:    cross priv_mode_m, mt_tag7, mop_rr_not_zimt;
`endif
`endif
    // settag with the tag table mvitt and pointer masking (mseccfg.PMM)
`ifdef SMVATAG_SUPPORTED
`ifdef SMMPM_SUPPORTED
`ifdef ZIMT_NO_M_VITT_RANGE
    cp_settag_mt_tag4_chunks:      cross priv_mode_m, mt_tag4, settag_chunk4, settag_imm;
    cp_settag_mt_tag4_rs1:         cross priv_mode_m, mt_tag4, settag_rs1;
`ifdef UDB_ZIMT_POINTER_TAG_WIDTH_7
    cp_settag_mt_tag7_chunks:      cross priv_mode_m, mt_tag7, settag_chunk7, settag_imm;
`endif
    cp_settag_addr_msb:            cross priv_mode_m, mt_enabled, settag_addr_msb;
    // MPRV with MPP = S, which needs S-mode pointer masking (menvcfg.PMM) and tag table (svitts, which settag ignores)
`ifdef S_SUPPORTED
`ifdef SMNPM_SUPPORTED
`ifdef SVATAG_SUPPORTED
    cp_settag_mprv:                cross priv_mode_m, mt_enabled, settag_mprv_s;
`endif
`endif
`endif
`endif
    // checktag and the implicit tag checks of loads and stores, which raise no exception with memory tagging enabled
    // in M-mode, where its trap handler runs: checktag of chunks with the matching tags, between chunks with a
    // mismatching one, and each kind of load and store
    cp_checktag_mt_tag4_chunks:    cross priv_mode_m, mt_tag4, checktag_chunk4, checktag_imm;
`ifdef UDB_ZIMT_POINTER_TAG_WIDTH_7
    cp_checktag_mt_tag7_chunks:    cross priv_mode_m, mt_tag7, checktag_chunk7, checktag_imm;
`endif
`ifdef ZIMT_NO_M_VITT_RANGE
    cp_checked_access:             cross priv_mode_m, mt_enabled, checked_access;
`ifdef UDB_MISALIGNED_LDST
    cp_checked_two_chunks:         cross priv_mode_m, mt_enabled, checked_load_store, checked_two_chunks;
`endif
    cp_checked_sp:                 cross priv_mode_m, mt_enabled, checked_load_store, checked_sp_base;
    cp_checked_order:              cross priv_mode_m, mt_enabled, checked_load_store, checked_order;
`ifdef ZCA_SUPPORTED
    cp_checked_sp_compressed:      cross priv_mode_m, mt_enabled, checked_sp_compressed;
`endif
`ifdef ZIMT_UNCHECKED_ACCESS_M
    cp_unchecked_access:           cross priv_mode_m, mt_enabled, unchecked_access_m;
`endif
`ifdef ZIMT_CHECKED_REGULAR_M
    cp_checked_regular:            cross priv_mode_m, mt_enabled, checked_regular_m;
`endif
    cp_checktag_sp:                cross priv_mode_m, mt_enabled, checktag_sp;
`endif
    // MPRV with MPP = S: loads and stores are checked with S-mode's MT_MODE and tag table, checktag with M-mode's.
    // S-mode's translation is Bare, and the tests of cp_checked_mprv to cp_checktag_mprv_m_pmm also enable memory
    // tagging in M-mode around loads and stores
`ifdef S_SUPPORTED
`ifdef SMNPM_SUPPORTED
`ifdef SVATAG_SUPPORTED
`ifdef ZIMT_NO_BARE_VITT_RANGE
`ifdef ZIMT_CHECKED_REGULAR_M
    cp_checked_regular_mprv:       cross priv_mode_m, regular_mprv_s, mprv_s_mt, checked_regular_mprv, checked_regular_result;
`endif
`ifdef ZIMT_CHECKED_AMO_LRSC
    cp_checked_regular_misaligned: cross priv_mode_m, regular_mprv_s, mprv_s_mt, regular_misaligned_bare;
`endif
`ifdef ZIMT_NO_M_VITT_RANGE
    cp_checked_mprv:               cross priv_mode_m, checked_mprv_s, mprv_s_mt, checked_load_store, checked_result;
    cp_checked_mprv_m_mt:          cross priv_mode_m, checked_mprv_s, mprv_m_mt, checked_load_store;
    cp_checked_mprv_mtag_i:        cross priv_mode_m, mprv_mtag_i_s, mprv_s_mt, checked_load_store;
    cp_checktag_mprv:              cross priv_mode_m, checktag_mprv_s, mprv_mt;
`ifdef ZIMT_MPRV_DIFF_PMM
    cp_checktag_mprv_m_pmm:        cross priv_mode_m, checktag_mprv_s, mprv_m_mt, mprv_s_pmm_diff;
`endif
`endif
`endif
`endif
`endif
`endif
    // On an M+U hart without S-mode (issue #143), M-mode MPRV = 1 with MPP = U has effective privilege U, where
    // memory tagging is disabled (xMT_MODE = 00) even with mseccfg.MT_MODE enabled: ld and sd are unchecked
`ifdef U_SUPPORTED
`ifndef S_SUPPORTED
`ifdef ZIMT_NO_M_VITT_RANGE
    mprv_u_no_s: coverpoint zimt_mprv_mpp(ins)
        iff ((zimt_checked_access(ins) inside {5'd3, 5'd11}) && (ins.current.insn[19:15] != 5'd2) &&
             !zimt_mstatus_mtag_i(ins) && (zimt_exception(ins) == 8'h00)) {
        type_option.weight = 0;
        bins mprv_u = {4'b1000};
    }
    cp_mprv_u_no_s_unchecked:      cross priv_mode_m, mt_enabled, mprv_u_no_s, checked_load_store;
`endif
`endif
`endif
    // MPRV with MPV = 1: loads and stores are checked with VS-mode's or VU-mode's MT_MODE and tag table, with Bare
    // translation
`ifdef H_SUPPORTED
`ifdef SSNPM_SUPPORTED
`ifdef SVATAG_SUPPORTED
`ifdef ZIMT_NO_BARE_VITT_RANGE
    cp_checked_mprv_v:             cross priv_mode_m, checked_mprv_v, checked_load_store, checked_result;
    cp_checked_mprv_v_mtag_i:      cross priv_mode_m, mprv_mtag_i_v, mprv_v_mt, checked_load_store;
    cp_checked_mprv_v_gva:         cross priv_mode_m, checked_mprv_v, checked_load_store, swcheck_gva_clear;
`endif
`endif
`endif
`endif
`endif
`endif
    // Sdtrig (Zimt_Sm_trigger), which needs S-mode, Smnpm, Svatag without its Bare VITT range, and an mcontrol6
    // trigger (one of 0-15, SDTRIG_MCONTROL6_ANY) that can match M-mode loads and stores with match = 0, with tdata2,
    // but neither Smvatag nor Smmpm: the tests use S-mode's memory tagging through MPRV
`ifdef S_SUPPORTED
`ifdef SMNPM_SUPPORTED
`ifdef SVATAG_SUPPORTED
`ifdef ZIMT_NO_BARE_VITT_RANGE
`ifdef SDTRIG_MCONTROL6_ANY
`ifdef UDB_SDTRIG_M_WRITABLE
`ifdef UDB_SDTRIG_MCONTROL6_LOAD_WRITABLE
`ifdef UDB_SDTRIG_MCONTROL6_STORE_WRITABLE
`ifdef UDB_SDTRIG_MCONTROL6_MATCH_LEGAL_VALUES_0
`ifdef UDB_TDATA2_IMPLEMENTED
    // Sdtrig (zimt_trigger): with MPRV = 1 and MPP = S, an M-mode load or store address trigger on the address of an
    // access whose pointer tag mismatches (Zimt_Sm_trigger) raises a breakpoint exception, which has priority over the
    // tag check, as the trigger fires before the access (the timing that the Debug spec suggests and the test
    // assumes)...
    trigger_before_check: coverpoint zimt_trigger(ins) {
        type_option.weight = 0;
        bins ld       = {8'h15};
        bins sd       = {8'h25};
`ifdef ZALRSC_SUPPORTED
        bins lr_d     = {8'h35};
        bins sc_d     = {8'h45};
`endif
`ifdef ZAAMO_SUPPORTED
        bins amoadd_d = {8'h55};
`endif
`ifdef ZICBOZ_SUPPORTED
        bins cbo_zero = {8'h65};
`endif
`ifdef V_SUPPORTED
        bins vle64_v    = {8'h85};
        bins vse64_v    = {8'h95};
        bins vlse64_v   = {8'hA5};
        bins vluxei64_v = {8'hB5};
        bins vle64ff_v  = {8'hC5};
`endif
    }
    // ...and per riscv-memory-tagging issue #142 (Q1: Option B), a load address trigger on the tag byte (mc_tag_va)
    // matches the load tag operation of checked regular loads and stores (breakpoint with mtval = mc_tag_va, outcome 1)
    trigger_tag_load: coverpoint zimt_trigger(ins) iff (zimt_trigger_xsl(ins) == 2'b01) {
        type_option.weight = 0;
        bins ld       = {8'h19};
        bins sd       = {8'h29};
`ifdef ZALRSC_SUPPORTED
        bins lr_d     = {8'h39};
        bins sc_d     = {8'h49};
`endif
`ifdef ZAAMO_SUPPORTED
        bins amoadd_d = {8'h59};
`endif
`ifdef ZICBOZ_SUPPORTED
        bins cbo_zero = {8'h69};
`endif
`ifdef V_SUPPORTED
        bins vle64_v  = {8'h89};
        bins vse64_v  = {8'h99};
`endif
    }
    // A store address trigger on mc_tag_va does NOT match load tag operations (no exception, outcome 0)
    trigger_tag_store_no_match: coverpoint zimt_trigger(ins) iff (zimt_trigger_xsl(ins) == 2'b10) {
        type_option.weight = 0;
        bins ld = {8'h18};
        bins sd = {8'h28};
    }
    // Unchecked accesses (MTAG_I = 1, sp-relative) perform no load tag and do not match load triggers at mc_tag_va
    trigger_unchecked_tag: coverpoint zimt_trigger_unchecked(ins) {
        type_option.weight = 0;
        bins mtag_i = {2'd1};
        bins sp     = {2'd2};
    }
    cp_trigger_before_check:        cross priv_mode_m, trigger_before_check;
    cp_trigger_tag_load:            cross priv_mode_m, trigger_tag_load;
    cp_trigger_tag_store_no_match:  cross priv_mode_m, trigger_tag_store_no_match;
    cp_trigger_unchecked_tag:       cross priv_mode_m, trigger_unchecked_tag;
`ifdef V_SUPPORTED
    trigger_vleff_elem1: coverpoint zimt_trigger_vleff_elem1(ins) {
        type_option.weight = 0;
        bins elem1_breakpoint = {1'b1};
    }
    cp_trigger_tag_load_vleff_elem1: cross priv_mode_m, trigger_vleff_elem1;
`endif
`ifdef SMVATAG_SUPPORTED
`ifdef SMMPM_SUPPORTED
`ifdef ZIMT_NO_M_VITT_RANGE
    // Per issue #142 (Q2: Option A), checktag and settag never match load or store triggers at va or mc_tag_va
    trigger_tag_ops: coverpoint zimt_trigger_tag_op(ins) {
        type_option.weight = 0;
        bins checktag_load_va      = {{2'd1, 2'd1, 2'd1}};
        bins checktag_store_va     = {{2'd1, 2'd2, 2'd1}};
        bins checktag_load_tag_va  = {{2'd1, 2'd1, 2'd2}};
        bins checktag_store_tag_va = {{2'd1, 2'd2, 2'd2}};
        bins settag_load_va        = {{2'd2, 2'd1, 2'd1}};
        bins settag_store_va       = {{2'd2, 2'd2, 2'd1}};
        bins settag_load_tag_va    = {{2'd2, 2'd1, 2'd2}};
        bins settag_store_tag_va   = {{2'd2, 2'd2, 2'd2}};
    }
    cp_trigger_tag_ops:            cross priv_mode_m, trigger_tag_ops;
`endif
`endif
`endif
`ifdef ZAAMO_SUPPORTED
    // An AMO is a load and a store for triggers: a load trigger and a store trigger on a mismatching amoadd.d
    trigger_amo: coverpoint zimt_trigger(ins) {
        type_option.weight = 0;
        bins amoadd_d = {8'h55};
    }
    trigger_xsl: coverpoint zimt_trigger_xsl(ins) {
        type_option.weight = 0;
        bins load  = {2'b01};
        bins store = {2'b10};
    }
    cp_trigger_amo_xsl:            cross priv_mode_m, trigger_amo, trigger_xsl;
`endif
`endif
`endif
`endif
`endif
`endif
`endif
`endif
`endif
`endif
`endif
    // S-mode loads and stores with mstatus.MTAG_I = 1, which only makes the loads and stores of M-mode with MPRV
    // unchecked: a load and a store with a mismatching pointer tag, whose software-check exception M-mode takes
    // (Zimt_S_checktag, with standard M-mode and Bare translation)
`ifdef S_SUPPORTED
`ifdef SVATAG_SUPPORTED
`ifdef SMNPM_SUPPORTED
`ifdef SV39_SUPPORTED
`ifdef ZIMT_NO_BARE_VITT_RANGE
    cp_checked_mtag_i:             cross priv_mode_s, mt_enabled, checked_satp_bare, checked_load_store, mtag_i_checked;
`endif
`endif
`endif
`endif
`endif
    // MPRV with MPP = U and Sv39 translation: a user page with PTE.MTAG is a tagged-data page (Zimt_S_checktag)
`ifdef S_SUPPORTED
`ifdef U_SUPPORTED
`ifdef SMNPM_SUPPORTED
`ifdef SSNPM_SUPPORTED
`ifdef SVATAG_SUPPORTED
`ifdef SV39_SUPPORTED
    cp_checked_mprv_u_page:        cross priv_mode_m, senvcfg_mt, mprv_u_page;
    // Protection of tag storage (Svatag): loads, and vector loads and stores, with MPRV and MPP = U in and around the
    // VITT range of U-mode, and a load in it with mstatus.MTAG_I = 1
    cp_vitt_mprv_u:                cross priv_mode_m, vitt_mprv_u_mode, vitt_width, vitt_mprv_u;
    cp_vitt_mtag_i:                cross priv_mode_m, vitt_mprv_u_mode, vitt_width, vitt_mtag_i;
    // Svukte, which Svatag depends on, qualifies the tag accesses with MPRV and MPP = U (senvcfg.UKTE)
`ifdef SVUKTE_SUPPORTED
    cp_svukte_tag_mprv:            cross priv_mode_m, vitt_mprv_u_mode, vitt_width, svukte_tag_mprv;
`endif
    // ...whose access faults clear mstatus.GVA
`ifdef H_SUPPORTED
    cp_vitt_mprv_u_gva:            cross priv_mode_m, vitt_mprv_u_mode, vitt_fault_no_gva;
`endif
`endif
`endif
`endif
`endif
`endif
`endif
    // MPRV with MPV = 1, MPP = U and two-stage translation: a VS-stage user page with PTE.MTAG is a tagged-data page
    // (Zimt_H_checktag)
`ifdef H_SUPPORTED
`ifdef SSNPM_SUPPORTED
`ifdef SVATAG_SUPPORTED
`ifdef SV39_SUPPORTED
    cp_checked_mprv_vu_page:       cross priv_mode_m, senvcfg_mt, mprv_vu_page;
    // Protection of tag storage (Svatag): loads with MPRV and MPV = 1 in the VITT range of VS-mode and VU-mode, and in
    // the tagged-data page before it, unchecked with mstatus.MTAG_I
    cp_vitt_mprv_v:                cross priv_mode_m, vitt_mprv_v_mode, vitt_width, vitt_mprv_v;
    // ...whose access faults set mstatus.GVA
    cp_vitt_mprv_v_gva:            cross priv_mode_m, vitt_mprv_v_mode, vitt_fault_gva;
`endif
`endif
`endif
`endif

`ifdef SMSTATEEN_SUPPORTED
`ifdef S_SUPPORTED
    // Smstateen and Ssstateen: mstateen0.MT gates the S-level and H-level CSRs of Zimt and Svatag below M-mode, and
    // hstateen0.MT the S-level ones in VS-mode. The MT bit is bit 53, the placeholder of the Sail model
    stateen_mt_s_csr: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins senvmtagexclude0 = {12'h5C0};
        bins senvmtagexclude1 = {12'h5C1};
`ifdef SVATAG_SUPPORTED
        bins svitts           = {12'h5C2};
        bins svittu           = {12'h5C3};
`endif
    }
    stateen_mt_csr: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins senvmtagexclude0 = {12'h5C0};
        bins senvmtagexclude1 = {12'h5C1};
`ifdef SVATAG_SUPPORTED
        bins svitts           = {12'h5C2};
        bins svittu           = {12'h5C3};
`endif
`ifdef H_SUPPORTED
        bins henvmtagexclude0 = {12'h6C0};
        bins henvmtagexclude1 = {12'h6C1};
`ifdef SVATAG_SUPPORTED
        bins vsvitts          = {12'h6C2};
        bins vsvittu          = {12'h6C3};
`endif
`endif
    }
    // The M-level CSRs of Zimt and Smvatag, which the MT bits do not gate
    stateen_mt_m_csr: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins mmtagexclude0    = {12'h7C0};
        bins mmtagexclude1    = {12'h7C1};
        bins menvmtagexclude0 = {12'h7C2};
        bins menvmtagexclude1 = {12'h7C3};
`ifdef SMVATAG_SUPPORTED
        bins mvitt            = {12'h7C4};
`endif
    }
    // mstateen0.MT before the instruction
    mstateen0_mt: coverpoint get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATEEN0)[53] {
        type_option.weight = 0;
        bins off = {1'b0};
        bins on  = {1'b1};
    }
    mstateen0_mt_off: coverpoint get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATEEN0)[53] {
        type_option.weight = 0;
        bins off = {1'b0};
    }
    mstateen0_mt_on: coverpoint get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATEEN0)[53] {
        type_option.weight = 0;
        bins on = {1'b1};
    }
    // The exception that the access raised: none, illegal instruction or virtual instruction
    stateen_mt_no_trap: coverpoint zimt_exception(ins) {
        type_option.weight = 0;
        bins none = {8'h00};
    }
    stateen_mt_illegal: coverpoint zimt_exception(ins) {
        type_option.weight = 0;
        bins illegal_instruction = {8'h42};
    }
    // mstateen0.MT written with csrs (set) and csrc (clear): the bit after the write. The boot code writes it with
    // csrw, so only the test's csrs and csrc count
    mstateen0_csr: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins mstateen0 = {CSR_MSTATEEN0};
    }
    rs1_mt: coverpoint ins.current.rs1_val[53] {
        type_option.weight = 0;
        bins mt = {1'b1};
    }
    mstateen0_mt_written: coverpoint {ins.current.insn[14:12], get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, CSR_MSTATEEN0)[53]}
                          iff (ins.current.insn[6:0] == 7'b1110011) {
        type_option.weight = 0;
        bins set   = {4'b010_1};
        bins clear = {4'b011_0};
    }

    // M-mode accesses the CSRs whatever mstateen0.MT, and so the M-level ones, which it does not gate
    cp_stateen_mt_m:        cross priv_mode_m, csr_access_op, stateen_mt_csr, mstateen0_mt, stateen_mt_no_trap;
    cp_stateen_mt_m_level:  cross priv_mode_m, csr_access_op, stateen_mt_m_csr, mstateen0_mt, stateen_mt_no_trap;
    // The set and clear forms of the accesses (zimt_csr_form), to senvmtagexclude0 and henvmtagexclude0, from each
    // mode in each state of the MT bits: the gating does not depend on the form (the signature records the outcomes)
    stateen_mt_form: coverpoint zimt_csr_form(ins) {
        type_option.weight = 0;
        bins csrrs  = {3'd1};
        bins csrrc  = {3'd2};
        bins csrrwi = {3'd3};
        bins csrrsi = {3'd4};
        bins csrrci = {3'd5};
    }
    stateen_mt_form_csr: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins senvmtagexclude0 = {12'h5C0};
`ifdef H_SUPPORTED
        bins henvmtagexclude0 = {12'h6C0};
`endif
    }
`ifdef H_SUPPORTED
    stateen_mt_state: coverpoint {get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATEEN0)[53],
                                  get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_HSTATEEN0)[53]} {
        type_option.weight = 0;
        wildcard bins m0 = {2'b0?};
        bins m1_h0       = {2'b10};
        bins m1_h1       = {2'b11};
    }
    cp_stateen_mt_forms:    cross priv_mode_m_hs_vs_u_vu, stateen_mt_form, stateen_mt_form_csr, stateen_mt_state;
`else
    cp_stateen_mt_forms:    cross priv_mode_m_s_u, stateen_mt_form, stateen_mt_form_csr, mstateen0_mt;
`endif
    // S-mode (HS-mode with H) accesses them with mstateen0.MT = 1, and raises an illegal instruction exception with 0
    cp_stateen_mt_s_off:    cross priv_mode_s, csr_access_op, stateen_mt_csr, mstateen0_mt_off, stateen_mt_illegal;
    cp_stateen_mt_s_on:     cross priv_mode_s, csr_access_op, stateen_mt_csr, mstateen0_mt_on, stateen_mt_no_trap;
    // U-mode raises an illegal instruction exception whatever mstateen0.MT
    cp_stateen_mt_u:        cross priv_mode_u, csr_access_op, stateen_mt_csr, mstateen0_mt, stateen_mt_illegal;
    // mstateen0.MT is writable
    cp_mstateen0_mt_write:  cross priv_mode_m, mstateen0_csr, rs1_mt, mstateen0_mt_written;
`ifdef H_SUPPORTED
    stateen_mt_h_csr: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins henvmtagexclude0 = {12'h6C0};
        bins henvmtagexclude1 = {12'h6C1};
`ifdef SVATAG_SUPPORTED
        bins vsvitts          = {12'h6C2};
        bins vsvittu          = {12'h6C3};
`endif
    }
    // {mstateen0.MT, hstateen0.MT} before the instruction, with mstateen0.MT = 1
    stateen_mt_h_off: coverpoint {get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATEEN0)[53],
                                  get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_HSTATEEN0)[53]} {
        type_option.weight = 0;
        bins m1_h0 = {2'b10};
    }
    stateen_mt_h_on: coverpoint {get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATEEN0)[53],
                                 get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_HSTATEEN0)[53]} {
        type_option.weight = 0;
        bins m1_h1 = {2'b11};
    }
    stateen_mt_virtual: coverpoint zimt_exception(ins) {
        type_option.weight = 0;
        bins virtual_instruction = {8'h56};
    }
    // {mstateen0.MT, hstateen0.MT} before the instruction, with mstateen0.MT = 0: the hstateen0.MT written before,
    // which reads 0 then
    stateen_mt_m0: coverpoint {get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATEEN0)[53],
                               get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_HSTATEEN0)[53]} {
        type_option.weight = 0;
        bins m0_h0 = {2'b00};
        bins m0_h1 = {2'b01};
    }
    // hstateen0.MT written with csrs and csrc while mstateen0.MT = 1, and with csrs while it is 0, when it stays
    // read-only zero: {funct3, mstateen0.MT before, hstateen0.MT after}
    hstateen0_csr: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins hstateen0 = {CSR_HSTATEEN0};
    }
    hstateen0_mt_written: coverpoint {ins.current.insn[14:12],
                                      get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATEEN0)[53],
                                      get_csr_val(ins.hart, ins.issue, `SAMPLE_AFTER, CSR_HSTATEEN0)[53]}
                          iff (ins.current.insn[6:0] == 7'b1110011) {
        type_option.weight = 0;
        bins set            = {5'b010_1_1};
        bins clear          = {5'b011_1_0};
        bins read_only_zero = {5'b010_0_0};
    }
    // A read of hstateen0 (csrr) while mstateen0.MT = 0 and the hstateen0.MT written before is 1, which reads 0:
    // {mstateen0.MT, hstateen0.MT written before, the bit read}
    hstateen0_mt_masked_read: coverpoint {get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATEEN0)[53],
                                          get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_HSTATEEN0)[53],
                                          ins.current.rd_val[53]}
                              iff ((ins.current.insn[19:12] == 8'b00000_010) && (ins.current.insn[6:0] == 7'b1110011)) {
        type_option.weight = 0;
        bins masked = {3'b0_1_0};
    }
    // {mstateen0.MT, hstateen0.MT} before the instruction, with mstateen0.MT = 1: both values of hstateen0.MT
    stateen_mt_m1: coverpoint {get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_MSTATEEN0)[53],
                               get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, CSR_HSTATEEN0)[53]} {
        type_option.weight = 0;
        bins m1_h0 = {2'b10};
        bins m1_h1 = {2'b11};
    }

    // VS-mode and VU-mode raise an illegal instruction exception with mstateen0.MT = 0, whatever hstateen0.MT was
    // written before
    cp_stateen_mt_v_off:    cross priv_mode_vs_vu, csr_access_op, stateen_mt_csr, stateen_mt_m0, stateen_mt_illegal;
    // With mstateen0.MT = 1, VS-mode accesses the S-level CSRs with hstateen0.MT = 1 (svitts and svittu reach vsvitts
    // and vsvittu) and raises a virtual instruction exception with 0, and for the H-level ones; so does VU-mode
    cp_stateen_mt_vs_h_off: cross priv_mode_vs, csr_access_op, stateen_mt_s_csr, stateen_mt_h_off, stateen_mt_virtual;
    cp_stateen_mt_vs_h_on:  cross priv_mode_vs, csr_access_op, stateen_mt_s_csr, stateen_mt_h_on, stateen_mt_no_trap;
    cp_stateen_mt_vs_hcsr:  cross priv_mode_vs, csr_access_op, stateen_mt_h_csr, stateen_mt_m1, stateen_mt_virtual;
    cp_stateen_mt_vu_on:    cross priv_mode_vu, csr_access_op, stateen_mt_csr, stateen_mt_m1, stateen_mt_virtual;
    // hstateen0.MT is writable while mstateen0.MT = 1, and read-only zero while it is 0
    cp_hstateen0_mt_write:  cross priv_mode_m, hstateen0_csr, rs1_mt, hstateen0_mt_written;
    // and reads 0 once mstateen0.MT is cleared while it is 1
    cp_hstateen0_mt_masked: cross priv_mode_m, hstateen0_csr, hstateen0_mt_masked_read;
`endif
    // Non-CSR instructions that implicitly read gated Zimt/Svatag CSRs (Zimt_Sm_stateen_instr; issue #141)
    stateen_disabled_instr: coverpoint zimt_stateen_instr(ins) {
        type_option.weight = 0;
        bins gentag   = {4'd1};
        bins addtag   = {4'd2};
        bins checktag = {4'd3};
        bins settag   = {4'd4};
        bins ld       = {4'd5};
        bins sd       = {4'd6};
    }
    stateen_gentag_op: coverpoint zimt_stateen_instr(ins) {
        type_option.weight = 0;
        bins gentag = {4'd1};
    }
    stateen_addtag_op: coverpoint zimt_stateen_instr(ins) {
        type_option.weight = 0;
        bins addtag = {4'd2};
    }
`ifdef H_SUPPORTED
    cp_stateen_mt_disabled_instr: cross priv_mode_hs_vs_u_vu, mt_disabled, mstateen0_mt_off, stateen_disabled_instr, stateen_mt_no_trap;
`else
    cp_stateen_mt_disabled_instr: cross priv_mode_s_u, mt_disabled, mstateen0_mt_off, stateen_disabled_instr, stateen_mt_no_trap;
`endif
`ifdef ZIMT_NO_BARE_VITT_RANGE
    cp_stateen_mt_gentag_s_off:   cross priv_mode_s, mt_tag4, mstateen0_mt_off, stateen_gentag_op, stateen_mt_no_trap;
    cp_stateen_mt_gentag_u_off:   cross priv_mode_u, mt_tag4, mstateen0_mt_off, stateen_gentag_op, stateen_mt_illegal;
    cp_stateen_mt_gentag_u_on:    cross priv_mode_u, mt_tag4, mstateen0_mt_on, stateen_gentag_op, stateen_mt_no_trap;
`ifdef H_SUPPORTED
    cp_stateen_mt_gentag_vs_off:  cross priv_mode_vs, mt_tag4, stateen_mt_m0, stateen_gentag_op, stateen_mt_illegal;
    cp_stateen_mt_gentag_vs_on:   cross priv_mode_vs, mt_tag4, stateen_mt_m1, stateen_gentag_op, stateen_mt_no_trap;
    cp_stateen_mt_gentag_vu_off:  cross priv_mode_vu, mt_tag4, stateen_mt_m0, stateen_gentag_op, stateen_mt_illegal;
    cp_stateen_mt_gentag_vu_hoff: cross priv_mode_vu, mt_tag4, stateen_mt_h_off, stateen_gentag_op, stateen_mt_virtual;
    cp_stateen_mt_gentag_vu_on:   cross priv_mode_vu, mt_tag4, stateen_mt_h_on, stateen_gentag_op, stateen_mt_no_trap;
    cp_stateen_mt_addtag:         cross priv_mode_hs_vs_u_vu, mt_tag4, stateen_mt_state, stateen_addtag_op, stateen_mt_no_trap;
`else
    cp_stateen_mt_addtag:         cross priv_mode_s_u, mt_tag4, mstateen0_mt, stateen_addtag_op, stateen_mt_no_trap;
`endif
`ifdef SVATAG_SUPPORTED
    stateen_tagop_checked: coverpoint zimt_stateen_instr(ins) {
        type_option.weight = 0;
        bins checktag = {4'd3};
        bins settag   = {4'd4};
        bins ld       = {4'd5};
        bins sd       = {4'd6};
    }
    stateen_tagop_sp: coverpoint zimt_stateen_instr(ins) iff (ins.current.rs1_val[63:60] != 4'd0) {
        type_option.weight = 0;
        bins ld_sp = {4'd7};
        bins sd_sp = {4'd8};
    }
`ifdef SMNPM_SUPPORTED
    cp_stateen_mt_tagop_s_off:    cross priv_mode_s, mt_tag4, mstateen0_mt_off, stateen_tagop_checked, stateen_mt_illegal;
    cp_stateen_mt_tagop_s_on:     cross priv_mode_s, mt_tag4, mstateen0_mt_on, stateen_tagop_checked, stateen_mt_no_trap;
    cp_stateen_mt_tagop_s_sp:     cross priv_mode_s, mt_tag4, mstateen0_mt_off, stateen_tagop_sp, stateen_mt_no_trap;
    // M-mode MPRV = 1 with MPP = S (Bare, MTAG_I = 0, non-sp ld/sd) is never gated by mstateen0.MT = 0
    stateen_mprv_s_access: coverpoint zimt_stateen_instr(ins)
        iff (!zimt_mstatus_mtag_i(ins) && (zimt_mprv_mpp(ins) == 4'b1001) && (zimt_mprv_mt(ins) == 4'b10_00) &&
             (zimt_atp_mode(ins, CSR_SATP) == 4'd0)) {
        type_option.weight = 0;
        bins ld = {4'd5};
        bins sd = {4'd6};
    }
    cp_stateen_mt_mprv:           cross priv_mode_m, stateen_mprv_s_access, mstateen0_mt_off, checked_result;
`endif
`ifdef SSNPM_SUPPORTED
    cp_stateen_mt_tagop_u_off:    cross priv_mode_u, mt_tag4, mstateen0_mt_off, stateen_tagop_checked, stateen_mt_illegal;
    cp_stateen_mt_tagop_u_on:     cross priv_mode_u, mt_tag4, mstateen0_mt_on, stateen_tagop_checked, stateen_mt_no_trap;
    cp_stateen_mt_tagop_u_sp:     cross priv_mode_u, mt_tag4, mstateen0_mt_off, stateen_tagop_sp, stateen_mt_no_trap;
`ifdef H_SUPPORTED
    cp_stateen_mt_tagop_v_off:    cross priv_mode_vs_vu, mt_tag4, stateen_mt_m0, stateen_tagop_checked, stateen_mt_illegal;
    cp_stateen_mt_tagop_v_hoff:   cross priv_mode_vs_vu, mt_tag4, stateen_mt_h_off, stateen_tagop_checked, stateen_mt_virtual;
    cp_stateen_mt_tagop_v_on:     cross priv_mode_vs_vu, mt_tag4, stateen_mt_h_on, stateen_tagop_checked, stateen_mt_no_trap;
    cp_stateen_mt_tagop_v_sp:     cross priv_mode_vs_vu, mt_tag4, stateen_mt_state, stateen_tagop_sp, stateen_mt_no_trap;
    // Checked HLV/HSV in HS-mode and HU-mode (V = 0): illegal with m0, allowed with m1_h0 (including mismatching
    // hlv -> software check to prove tag checking is active); MTAG_I and HLVX unchecked with guest MT enabled
    stateen_hlsv_op: coverpoint zimt_hlsv(ins) iff (!zimt_hstatus_mtag_i(ins) && (zimt_hlsv_mt_mode(ins) == 2'b10)) {
        type_option.weight = 0;
        bins hlv = {3'd1};
        bins hsv = {3'd2};
    }
    stateen_hlsv_hlv: coverpoint zimt_hlsv(ins) iff (!zimt_hstatus_mtag_i(ins) && (zimt_hlsv_mt_mode(ins) == 2'b10)) {
        type_option.weight = 0;
        bins hlv = {3'd1};
    }
    stateen_mt_swcheck: coverpoint zimt_exception(ins) {
        type_option.weight = 0;
        bins software_check = {8'h52};
    }
    stateen_hlsv_unchecked: coverpoint {zimt_hlsv(ins), zimt_hstatus_mtag_i(ins)}
        iff ((zimt_exception(ins) == 8'h00) && (zimt_hlsv_mt_mode(ins) == 2'b10)) {
        type_option.weight = 0;
        bins hlv_mtag_i = {{3'd1, 1'b1}};
        bins hlvx       = {{3'd4, 1'b0}};
    }
    cp_stateen_mt_hlsv_hs_off:      cross priv_mode_hs, mstateen0_mt_off, stateen_hlsv_op, stateen_mt_illegal;
    cp_stateen_mt_hlsv_hs_on:       cross priv_mode_hs, stateen_mt_h_off, stateen_hlsv_op, stateen_mt_no_trap;
    cp_stateen_mt_hlsv_hs_mismatch: cross priv_mode_hs, stateen_mt_h_off, stateen_hlsv_hlv, stateen_mt_swcheck;
    cp_stateen_mt_hlsv_unchecked:   cross priv_mode_hs, mstateen0_mt_off, stateen_hlsv_unchecked;
    cp_stateen_mt_hlsv_hu_off:      cross priv_mode_u, mstateen0_mt_off, stateen_hlsv_op, stateen_mt_illegal;
    cp_stateen_mt_hlsv_hu_on:       cross priv_mode_u, stateen_mt_h_off, stateen_hlsv_op, stateen_mt_no_trap;
    cp_stateen_mt_hlsv_hu_mismatch: cross priv_mode_u, stateen_mt_h_off, stateen_hlsv_hlv, stateen_mt_swcheck;
`endif
`endif
`endif
`endif
`ifdef SVATAG_SUPPORTED
`ifdef SMNPM_SUPPORTED
`ifdef SV39_SUPPORTED
    stateen_paged: coverpoint zimt_stateen_paged(ins) {
        type_option.weight = 0;
        bins untagged_in_vitt_m0 = {2'd1};
        bins tagged_m0_illegal   = {2'd2};
        bins untagged_in_vitt_m1 = {2'd3};
    }
    cp_stateen_mt_paged:          cross priv_mode_s, stateen_paged;
`endif
`endif
`endif
`endif
`endif

endgroup
`endif

`ifdef S_SUPPORTED
covergroup Zimt_S_cg with function sample(ins_t ins);
    option.per_instance = 0;
    `include "general/RISCV_coverage_standard_coverpoints.svh"
    `include "general/Zimt_coverpoints.svh"

    // Memory tagging disabled (S-mode, menvcfg.MT_MODE = 00)
    cp_gentag_mt_disabled:        cross priv_mode_s, mt_disabled, gentag_rd;
    cp_addtag_mt_disabled_imm:    cross priv_mode_s, mt_disabled, addtag_imm;
    cp_addtag_mt_disabled_rd:     cross priv_mode_s, mt_disabled, addtag_rd;
    cp_addtag_mt_disabled_rs1:    cross priv_mode_s, mt_disabled, addtag_rs1;
    cp_addtag_mt_disabled_rd_rs1: cross priv_mode_s, mt_disabled, addtag_rd_rs1;
    cp_checktag_mt_disabled_imm:  cross priv_mode_s, mt_disabled, checktag_imm;
    cp_checktag_mt_disabled_rs1:  cross priv_mode_s, mt_disabled, checktag_rs1;
    cp_settag_mt_disabled_imm:    cross priv_mode_s, mt_disabled, settag_imm;
    cp_settag_mt_disabled_rs1:    cross priv_mode_s, mt_disabled, settag_rs1;
    cp_mop_rr_not_zimt:           cross priv_mode_s, mt_disabled, mop_rr_not_zimt;

    // CSRs written in S-mode, and the access to the exclusion mask CSRs from S-mode
    senvcfg: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins senvcfg = {CSR_SENVCFG};
    }
    senvmtagexclude0: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins senvmtagexclude0 = {12'h5C0};
    }
    senvmtagexclude1: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins senvmtagexclude1 = {12'h5C1};
    }
    scause: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins scause = {CSR_SCAUSE};
    }
    cp_mt_mode_warl:       cross priv_mode_s, csrrw, senvcfg, mt_mode_before, mt_mode_written;
    cp_mtagexclude0_warl:  cross priv_mode_s, csrrw, senvmtagexclude0, mtagexclude0_written;
    cp_mtagexclude1_write: cross priv_mode_s, csrrw, senvmtagexclude1, mtagexclude1_written;
    cp_swcheck_cause:      cross priv_mode_s, csrrw, scause, swcheck_cause;
    cp_csr_access:         cross priv_mode_s, csr_access_op, mtagexclude_csr;

    // Memory tagging enabled (menvcfg.MT_MODE = 10, or 11 with 7-bit tags), with Bare translation
`ifdef ZIMT_NO_BARE_VITT_RANGE
    cp_gentag_mt_enabled:  cross priv_mode_s, mt_enabled, gentag;
    cp_addtag_mt_enabled:  cross priv_mode_s, mt_enabled, addtag_wrap;
`endif
    // settag with Sv39 translation, the tag table svitts and pointer masking (menvcfg.PMM)
`ifdef SVATAG_SUPPORTED
`ifdef SMNPM_SUPPORTED
`ifdef SV39_SUPPORTED
    cp_settag_mt_enabled:  cross priv_mode_s, mt_enabled, settag_exception;
    cp_settag_addr_msb:    cross priv_mode_s, mt_enabled, settag_addr_msb;
    // checktag with Sv39 translation, and loads and stores of a page without PTE.MTAG, which are not tag checked
    cp_checktag_mt_enabled: cross priv_mode_s, mt_enabled, checktag_exception;
    cp_checktag_addr_msb:   cross priv_mode_s, mt_enabled, checktag_addr_msb;
    cp_checked_translated:  cross priv_mode_s, mt_enabled, checked_load_store, checked_satp_translated;
    // PTE.MTAG with Sv39: loads and stores checked in tagged-data pages, not in pages with X = 1 or (supervisor
    // accesses) in user pages, over two pages checked in both if either is a supervisor tagged-data page, and not
    // from tagcheck-exempt code pages; PTE.MTAG reserved in non-leaf PTEs, ignored with memory tagging disabled
    cp_checked_tagged_page: cross priv_mode_s, mt_enabled, checked_load_store, mtag_tagged_page, checked_result;
    cp_unchecked_page:      cross priv_mode_s, mt_enabled, checked_load_store, mtag_unchecked_page;
`ifdef ZIMT_CHECKED_REGULAR
    cp_checked_regular_tagged_page: cross priv_mode_s, mt_enabled, regular_tagged_page, checked_regular, checked_regular_result;
    cp_unchecked_regular_page: cross priv_mode_s, mt_enabled, regular_unchecked_page, checked_regular;
`endif
`ifdef ZIMT_UNCHECKED_ACCESS
    // Zicbom (cbo.clean/flush/inval) and Zicbop (prefetch.i/r/w) on a tagged-data page with a mismatching tag (issue #136)
    unchecked_cmo_tagged_page: coverpoint zimt_unchecked_access(ins)
        iff ((zimt_atp_mode(ins, CSR_SATP) != 4'd0) && (zimt_exception(ins) == 8'h00) &&
             ((zimt_mt_mode(ins) == 2'b11) ? (ins.current.rs1_val[63:57] != 7'd0) : (ins.current.rs1_val[63:60] != 4'd0)) &&
             (zimt_mtag_page(zimt_vitt_masked(ins, ins.current.rs1_val)) == 3'd1)) {
        type_option.weight = 0;
`ifdef ZICBOP_SUPPORTED
        bins prefetch_i = {4'd8};
        bins prefetch_r = {4'd1};
        bins prefetch_w = {4'd2};
`endif
`ifdef ZICBOM_SUPPORTED
        bins cbo_clean  = {4'd3};
        bins cbo_flush  = {4'd4};
        bins cbo_inval  = {4'd7};
`endif
    }
    cp_unchecked_cmo_tagged_page: cross priv_mode_s, mt_enabled, unchecked_cmo_tagged_page;
`endif
`ifdef V_SUPPORTED
    // Fault-only-first vle64ff.v load-tag page fault at element 0 (traps, vl unchanged), element 1 active (vl = 1)
    // and element 1 masked off (vl = 2 unchanged; issue #134)
    vleff_tag_fault: coverpoint zimt_vleff_tag_fault(ins) {
        type_option.weight = 0;
        bins elem0_fault   = {2'd1};
        bins elem1_trimmed = {2'd2};
        bins elem1_masked  = {2'd3};
    }
    cp_vleff_tag_fault: cross priv_mode_s, mt_enabled, vleff_tag_fault;
`endif
`ifdef ZAAMO_SUPPORTED
    cp_checked_regular_misaligned: cross priv_mode_s, mt_enabled, regular_tagged_page, regular_misaligned_paged;
`endif
    cp_mtag_mt_disabled:    cross priv_mode_s, mt_disabled, checked_load_store, mtag_ignored;
    cp_mtag_nonleaf:        cross priv_mode_s, mtag_nonleaf_fault;
    // Over two pages, with misaligned loads and stores performed byte by byte, so also over two pages
`ifdef UDB_MISALIGNED_LDST
`ifdef UDB_MISALIGNED_SPLIT_STRATEGY_SEQUENTIAL_BYTES
    cp_checked_straddle:    cross priv_mode_s, mt_enabled, mtag_straddle_checked, checked_result;
    cp_unchecked_straddle:  cross priv_mode_s, mt_enabled, mtag_straddle_unchecked;
    cp_checked_straddle_fault: cross priv_mode_s, mt_enabled, mtag_straddle_fault;
`endif
`endif
    cp_mtag_code_access:    cross priv_mode_s, mt_enabled, checked_load_store, mtag_code_access;
    cp_mtag_code_checktag:  cross priv_mode_s, mt_enabled, mtag_code_checktag;
`ifdef ZCA_SUPPORTED
    cp_mtag_code_straddle:  cross priv_mode_s, mt_enabled, mtag_code_straddle;
`endif
    // Protection of tag storage (Svatag): regular accesses and settag in and around the VITT range of S-mode, settag of
    // 16 chunks into it, and with memory tagging disabled none
    cp_vitt:                cross priv_mode_s, mt_enabled, vitt_s;
    cp_vitt_settag_16:      cross priv_mode_s, mt_enabled, vitt_settag_16;
    cp_vitt_mt_disabled:    cross priv_mode_s, mt_disabled, vitt_mt_disabled;
    // ...whose access faults clear hstatus.GVA (mstatus.GVA)
`ifdef H_SUPPORTED
    cp_vitt_gva:            cross priv_mode_s, mt_enabled, vitt_fault_no_gva;
`endif
    // checktag and the implicit tag checks of loads and stores with Bare translation (satp), which raise no
    // exception, as in M-mode: the M-mode trap handler reads the trapping instruction with MPRV and MPP = S
`ifdef ZIMT_NO_BARE_VITT_RANGE
    cp_checked_access:      cross priv_mode_s, mt_enabled, checked_satp_bare, checked_access;
`ifdef UDB_MISALIGNED_LDST
    cp_checked_two_chunks:  cross priv_mode_s, mt_enabled, checked_satp_bare, checked_load_store, checked_two_chunks;
`endif
    cp_checked_sp:          cross priv_mode_s, mt_enabled, checked_satp_bare, checked_load_store, checked_sp_base;
`ifdef ZCA_SUPPORTED
    cp_checked_sp_compressed: cross priv_mode_s, mt_enabled, checked_sp_compressed;
`endif
    cp_checked_order:       cross priv_mode_s, mt_enabled, checked_satp_bare, checked_load_store, checked_order;
`ifdef ZIMT_UNCHECKED_ACCESS
    cp_unchecked_access:    cross priv_mode_s, mt_enabled, unchecked_satp_bare, unchecked_access;
`endif
`ifdef ZIMT_CHECKED_REGULAR
    cp_checked_regular:     cross priv_mode_s, mt_enabled, regular_satp_bare, checked_regular;
`endif
    cp_checktag_sp:         cross priv_mode_s, mt_enabled, checktag_sp;
`endif
`endif
`endif
`endif

endgroup
`endif

`ifdef U_SUPPORTED
covergroup Zimt_U_cg with function sample(ins_t ins);
    option.per_instance = 0;
    `include "general/RISCV_coverage_standard_coverpoints.svh"
    `include "general/Zimt_coverpoints.svh"

    // Memory tagging disabled (U-mode, senvcfg.MT_MODE = 00)
    cp_gentag_mt_disabled:        cross priv_mode_u, mt_disabled, gentag_rd;
    cp_addtag_mt_disabled_imm:    cross priv_mode_u, mt_disabled, addtag_imm;
    cp_addtag_mt_disabled_rd:     cross priv_mode_u, mt_disabled, addtag_rd;
    cp_addtag_mt_disabled_rs1:    cross priv_mode_u, mt_disabled, addtag_rs1;
    cp_addtag_mt_disabled_rd_rs1: cross priv_mode_u, mt_disabled, addtag_rd_rs1;
    cp_checktag_mt_disabled_imm:  cross priv_mode_u, mt_disabled, checktag_imm;
    cp_checktag_mt_disabled_rs1:  cross priv_mode_u, mt_disabled, checktag_rs1;
    cp_settag_mt_disabled_imm:    cross priv_mode_u, mt_disabled, settag_imm;
    cp_settag_mt_disabled_rs1:    cross priv_mode_u, mt_disabled, settag_rs1;
    cp_mop_rr_not_zimt:           cross priv_mode_u, mt_disabled, mop_rr_not_zimt;

    // Access to the exclusion mask CSRs from U-mode
    cp_csr_access:         cross priv_mode_u, csr_access_op, mtagexclude_csr;

    // On an M+U hart without S-mode (issue #143), memory tagging is unsupported and always disabled in U-mode even
    // when M-mode sets menvcfg.MT_MODE, mmtagexclude and mvitt (require mmtagexclude0 != 0 so earlier _mt_disabled_tests
    // cannot satisfy this coverpoint, while staying compatible with harts where menvcfg.MT_MODE is read-only zero)
`ifndef S_SUPPORTED
    u_no_s_instr: coverpoint zimt_stateen_instr(ins)
        iff ((zimt_exception(ins) == 8'h00) &&
             (get_csr_val(ins.hart, ins.issue, `SAMPLE_BEFORE, 12'h7C0)[15:0] != 16'h0) &&
             (!zimt_is_gentag(ins) || (ins.current.rd_val == '0)) &&
             (!zimt_is_addtag(ins) || (ins.current.rd_val == ins.current.rs1_val)) &&
             (!((ins.current.insn ==? LD) || (ins.current.insn ==? SD)) || (ins.current.insn[19:15] != 5'd2))) {
        type_option.weight = 0;
        bins gentag   = {4'd1};
        bins addtag   = {4'd2};
        bins checktag = {4'd3};
        bins settag   = {4'd4};
        bins ld       = {4'd5};
        bins sd       = {4'd6};
    }
    cp_u_no_s_mt_disabled: cross priv_mode_u, u_no_s_instr;
`endif

    // Memory tagging enabled (senvcfg.MT_MODE = 10, or 11 with 7-bit tags), which needs S-mode, with Bare translation
`ifdef S_SUPPORTED
`ifdef ZIMT_NO_BARE_VITT_RANGE
    cp_gentag_mt_enabled:  cross priv_mode_u, mt_enabled, gentag;
    cp_addtag_mt_enabled:  cross priv_mode_u, mt_enabled, addtag_wrap;
    // settag with the tag table svittu and pointer masking (senvcfg.PMM)
`ifdef SVATAG_SUPPORTED
`ifdef SSNPM_SUPPORTED
    cp_settag_mt_enabled:  cross priv_mode_u, mt_enabled, settag_bare_exception;
    // checktag and the implicit tag checks of loads and stores, without address translation
    cp_checktag_mt_enabled: cross priv_mode_u, mt_enabled, checktag_bare_exception;
    cp_checked_access:      cross priv_mode_u, mt_enabled, checked_access, checked_result;
    cp_checked_two_chunks:  cross priv_mode_u, mt_enabled, checked_load_store, checked_two_chunks, checked_two_chunk_result;
    cp_checked_sp:          cross priv_mode_u, mt_enabled, checked_load_store, checked_sp_base;
    cp_checked_order:       cross priv_mode_u, mt_enabled, checked_load_store, checked_order, checked_result;
`ifdef ZCA_SUPPORTED
    cp_checked_sp_compressed: cross priv_mode_u, mt_enabled, checked_sp_compressed;
`endif
`ifdef ZIMT_UNCHECKED_ACCESS
    cp_unchecked_access:    cross priv_mode_u, mt_enabled, unchecked_access;
`endif
`ifdef ZIMT_CHECKED_REGULAR
    cp_checked_regular:     cross priv_mode_u, mt_enabled, checked_regular, checked_regular_result;
`endif
    cp_checktag_sp:         cross priv_mode_u, mt_enabled, checktag_sp, checktag_result;
`ifdef RVMODEL_ACCESS_FAULT_ADDRESS_LOAD
    cp_checked_fault:       cross priv_mode_u, mt_enabled, checked_fault;
`endif
`endif
`endif
`endif
`endif
    // Protection of tag storage (Svatag): in U-mode with Sv39 (Zimt_S_checktag), a load and settag in the first page
    // of the VITT range of U-mode, whose access faults clear hstatus.GVA
`ifdef S_SUPPORTED
`ifdef SVATAG_SUPPORTED
`ifdef SMNPM_SUPPORTED
`ifdef SSNPM_SUPPORTED
`ifdef SV39_SUPPORTED
    cp_vitt_u:              cross priv_mode_u, mt_enabled, vitt_direct;
`ifdef H_SUPPORTED
    cp_vitt_u_gva:          cross priv_mode_u, mt_enabled, vitt_fault_no_gva;
`endif
    // Svukte, which Svatag depends on, qualifies the tag accesses of U-mode (senvcfg.UKTE)
`ifdef SVUKTE_SUPPORTED
    cp_svukte_tag:          cross priv_mode_u, vitt_width, svukte_tag_u;
`endif
`endif
`endif
`endif
`endif
`endif

endgroup
`endif

`ifdef H_SUPPORTED
covergroup Zimt_H_cg with function sample(ins_t ins);
    option.per_instance = 0;
    `include "general/RISCV_coverage_standard_coverpoints.svh"
    `include "general/Zimt_coverpoints.svh"

    // Memory tagging disabled (VS-mode with henvcfg.MT_MODE = 00, VU-mode with senvcfg.MT_MODE = 00)
    cp_gentag_mt_disabled:        cross priv_mode_vs_vu, mt_disabled, gentag_rd;
    cp_addtag_mt_disabled_imm:    cross priv_mode_vs_vu, mt_disabled, addtag_imm;
    cp_addtag_mt_disabled_rd:     cross priv_mode_vs_vu, mt_disabled, addtag_rd;
    cp_addtag_mt_disabled_rs1:    cross priv_mode_vs_vu, mt_disabled, addtag_rs1;
    cp_addtag_mt_disabled_rd_rs1: cross priv_mode_vs_vu, mt_disabled, addtag_rd_rs1;
    cp_checktag_mt_disabled_imm:  cross priv_mode_vs_vu, mt_disabled, checktag_imm;
    cp_checktag_mt_disabled_rs1:  cross priv_mode_vs_vu, mt_disabled, checktag_rs1;
    cp_settag_mt_disabled_imm:    cross priv_mode_vs_vu, mt_disabled, settag_imm;
    cp_settag_mt_disabled_rs1:    cross priv_mode_vs_vu, mt_disabled, settag_rs1;
    cp_mop_rr_not_zimt:           cross priv_mode_vs_vu, mt_disabled, mop_rr_not_zimt;

    // CSRs written in HS-mode, and the access to the exclusion mask CSRs from VS-mode and VU-mode
    henvcfg: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins henvcfg = {CSR_HENVCFG};
    }
    hstatus: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins hstatus = {CSR_HSTATUS};
    }
    henvmtagexclude0: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins henvmtagexclude0 = {12'h6C0};
    }
    henvmtagexclude1: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins henvmtagexclude1 = {12'h6C1};
    }
    hedeleg: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins hedeleg = {CSR_HEDELEG};
    }
    vscause: coverpoint ins.current.insn[31:20] {
        type_option.weight = 0;
        bins vscause = {CSR_VSCAUSE};
    }
    cp_mt_mode_warl:       cross priv_mode_hs, csrrw, henvcfg, mt_mode_before, mt_mode_written;
    cp_vumt_mode_warl:     cross priv_mode_hs, csrrw, hstatus, mt_mode_before, mt_mode_written;
    cp_mtagexclude0_warl:  cross priv_mode_hs, csrrw, henvmtagexclude0, mtagexclude0_written;
    cp_mtagexclude1_write: cross priv_mode_hs, csrrw, henvmtagexclude1, mtagexclude1_written;
    cp_swcheck_deleg:      cross priv_mode_hs, csrs_csrc, hedeleg, swcheck_bit;
    cp_swcheck_cause:      cross priv_mode_hs, csrrw, vscause, swcheck_cause;
    cp_csr_access:         cross priv_mode_vs_vu, csr_access_op, mtagexclude_csr;
    // hstatus.MTAG_I: set and cleared
    cp_mtag_i_write:       cross priv_mode_hs, csrs_csrc, hstatus, mtag_i_h_written;

    // Memory tagging enabled (VS-mode: henvcfg.MT_MODE, VU-mode: senvcfg.MT_MODE = 10, or 11 with 7-bit tags), with
    // Bare vsatp and hgatp
`ifdef ZIMT_NO_BARE_VITT_RANGE
    cp_gentag_mt_enabled:  cross priv_mode_vs_vu, mt_enabled, gentag;
    cp_addtag_mt_enabled:  cross priv_mode_vs_vu, mt_enabled, addtag_wrap;
`endif
    // settag with the tag tables vsvitts (VS-mode) and vsvittu (VU-mode), and pointer masking (henvcfg.PMM,
    // senvcfg.PMM)
`ifdef SVATAG_SUPPORTED
`ifdef SSNPM_SUPPORTED
`ifdef ZIMT_NO_BARE_VITT_RANGE
    cp_settag_mt_enabled:  cross priv_mode_vs_vu, mt_enabled, settag;
`endif
    // VS-mode with guest translation: two-stage (vsatp = Sv39, hgatp = Sv39x4) or the G stage only (vsatp Bare)
`ifdef SV39_SUPPORTED
    cp_settag_two_stage:   cross priv_mode_vs, mt_enabled, settag_two_stage_exception;
`ifdef ZIMT_NO_BARE_VITT_RANGE
    cp_settag_g_stage:     cross priv_mode_vs, mt_enabled, settag_g_stage_exception;
`endif
`endif
    // checktag and the implicit tag checks of integer loads and stores, with Bare vsatp and hgatp
`ifdef ZIMT_NO_BARE_VITT_RANGE
    cp_checktag_mt_enabled: cross priv_mode_vs_vu, mt_enabled, checktag_bare_exception;
    cp_checked_access:      cross priv_mode_vs_vu, mt_enabled, checked_int_access, checked_result;
    cp_checked_two_chunks:  cross priv_mode_vs_vu, mt_enabled, checked_load_store, checked_two_chunks, checked_two_chunk_result;
    cp_checked_sp:          cross priv_mode_vs_vu, mt_enabled, checked_load_store, checked_sp_base;
    cp_checked_order:       cross priv_mode_vs_vu, mt_enabled, checked_load_store, checked_order, checked_result;
`ifdef ZCA_SUPPORTED
    cp_checked_sp_compressed: cross priv_mode_vs_vu, mt_enabled, checked_sp_int_compressed;
`endif
`ifdef ZIMT_UNCHECKED_ACCESS
    cp_unchecked_access:    cross priv_mode_vs_vu, mt_enabled, unchecked_access;
`endif
`ifdef ZIMT_CHECKED_REGULAR
    cp_checked_regular:     cross priv_mode_vs_vu, mt_enabled, checked_regular, checked_regular_result;
`endif
    cp_checktag_sp:         cross priv_mode_vs_vu, mt_enabled, checktag_sp, checktag_result;
    cp_swcheck_to_vs:       cross priv_mode_vu, mt_enabled, swcheck_to_vs;
    // hstatus.MTAG_I = 1, which only makes HLV and HSV unchecked: a load and a store with a mismatching pointer tag
    cp_checked_hstatus_mtag_i: cross priv_mode_vs_vu, mt_enabled, checked_load_store, hstatus_mtag_i_checked;
    // The software-check exception of a mismatch, which HS-mode takes, leaves hstatus.GVA clear
    cp_swcheck_gva:         cross priv_mode_vs_vu, checked_load_store, swcheck_gva_clear;
`ifdef RVMODEL_ACCESS_FAULT_ADDRESS_LOAD
    cp_checked_fault:       cross priv_mode_vs_vu, mt_enabled, checked_tag_fault;
`endif
    // HLV and HSV in HS-mode and HU-mode with Bare vsatp and hgatp, checked with the memory tagging of their guest
    // mode: VS-mode (hstatus.SPVP = 1) or VU-mode, whose MT_MODE is senvcfg's in HS-mode and hstatus.VUMT_MODE in
    // HU-mode; not with hstatus.MTAG_I = 1, and HLVX never
    cp_hlsv_checked:        cross priv_mode_hs, hlsv_mt, hlsv_spvp, hlsv_access_bare, hlsv_result;
    cp_hlsv_vu_field_hs:    cross priv_mode_hs, hlsv_vu_hs;
    cp_hlsv_vu_field_hu:    cross priv_mode_u, hlsv_vu_hu;
    cp_hlsv_mtag_i:         cross priv_mode_hs, hlsv_mtag_i;
    cp_hlvx:                cross priv_mode_hs, hlvx_checked;
`endif
    // ...and their software-check exception sets hstatus.GVA (also with two-stage translation)
    cp_hlsv_gva:            cross priv_mode_hs, hlsv_access, hlsv_swcheck_gva;
    // checktag in VS-mode with guest translation; loads and stores, which with two-stage translation (first-stage
    // paging) are tag checked only in a page whose VS-stage leaf PTE has PTE.MTAG, and are with the G stage only;
    // and a G-stage leaf PTE with PTE.MTAG, which is reserved there
`ifdef SV39_SUPPORTED
    cp_checktag_two_stage:  cross priv_mode_vs, mt_enabled, checktag_two_stage_exception;
`ifdef ZIMT_NO_BARE_VITT_RANGE
    cp_checktag_g_stage:    cross priv_mode_vs, mt_enabled, checktag_g_stage_exception;
`endif
    cp_checked_translated:  cross priv_mode_vs, mt_enabled, checked_load_store, checked_vsatp_translated;
    cp_checked_vs_tagged_page: cross priv_mode_vs, mt_enabled, checked_load_store, vs_mtag_page, checked_result;
`ifdef ZIMT_NO_BARE_VITT_RANGE
    cp_checked_g_stage:     cross priv_mode_vs, mt_enabled, checked_load_store, checked_g_stage_result;
`endif
    cp_mtag_g_stage:        cross priv_mode_vs, mtag_g_stage_fault;
    // HLV and HSV (hstatus.SPVP = 1) with two-stage translation: checked in a VS-stage tagged-data page, not in a page
    // without PTE.MTAG or a user page; their tag loads take guest translation faults; and VS-stage tagcheck-exempt
    // code pages
    cp_hlsv_paged:          cross priv_mode_hs, hlsv_mt, hlsv_access, hlsv_paged;
    // Protection of tag storage (Svatag): HLV and HSV in the VITT range of their guest mode, in HS-mode and in HU-mode
    // (VU-mode with hstatus.VUMT_MODE)
    cp_vitt_hlsv:           cross priv_mode_hs, vitt_width, hlsv_spvp, vitt_hlsv;
    cp_vitt_hlsv_hu:        cross priv_mode_u, vitt_width, vitt_hlsv;
    cp_vitt_hlvx:           cross priv_mode_hs, vitt_width, vitt_hlvx;
    // ...and the accesses of VS-mode and VU-mode themselves
    cp_vitt_v:              cross priv_mode_vs_vu, mt_enabled, vitt_direct;
    // Their access faults set hstatus.GVA
    cp_vitt_hlsv_gva:       cross priv_mode_hs, hlsv_spvp, vitt_fault_gva;
    cp_vitt_hlsv_hu_gva:    cross priv_mode_u, vitt_fault_gva;
    cp_vitt_v_gva:          cross priv_mode_vs_vu, vitt_fault_gva;
    // Svukte, which Svatag depends on, qualifies the tag accesses of VU-mode (senvcfg.UKTE) and of HLV with
    // hstatus.SPVP = 0 (hstatus.HUKTE in HU-mode, senvcfg.UKTE in HS-mode)
`ifdef SVUKTE_SUPPORTED
    cp_svukte_tag_v:        cross priv_mode_vu, vitt_width, svukte_tag_v;
    cp_svukte_tag_hu:       cross priv_mode_u, vitt_width, svukte_tag_hu;
    cp_svukte_tag_hs:       cross priv_mode_hs, vitt_width, svukte_tag_hs;
`endif
    cp_vs_mtag_code_access: cross priv_mode_vs, mt_enabled, checked_load_store, vs_mtag_code_access;
    // A guest-page fault in an implicit access of the VS-stage walk writes the pseudoinstruction to htinst, which
    // deposits the MTAG bit of the code page in hstatus.MTAG_I
    cp_mtag_i_deposit:      cross priv_mode_vs, mtag_i_deposit;
`endif
`endif
`endif

endgroup
`endif

function void zimt_sample(int hart, int issue, ins_t ins);
    `ifndef EXCLUDE_SM
        Zimt_Sm_cg.sample(ins);
    `endif
    `ifdef S_SUPPORTED
        Zimt_S_cg.sample(ins);
    `endif
    `ifdef U_SUPPORTED
        Zimt_U_cg.sample(ins);
    `endif
    `ifdef H_SUPPORTED
        Zimt_H_cg.sample(ins);
    `endif
endfunction
