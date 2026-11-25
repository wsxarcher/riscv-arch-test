// Experimental RISC-V extensions header
// Copyright (c) Qualcomm Technologies, Inc. and/or its subsidiaries.
// SPDX-License-Identifier: Apache-2.0
// Contains a macro for each instruction from an unratified RISC-V extension
// so tests can be compiled without requiring the experimental extensions to
// be implemented in the compiler


#ifndef RISCV_ARCH_TEST_EXPERIMENTAL_H
#define RISCV_ARCH_TEST_EXPERIMENTAL_H

#if defined(__ASSEMBLER__) && defined(ENABLE_EXPERIMENTAL_EXTENSIONS)

.macro beqi rs1, cimm, target
  .if \cimm == -1
    .insn b 0x63, 2, \rs1, x0, \target
  .else
    .insn b 0x63, 2, \rs1, x\cimm, \target
  .endif
.endm

.macro bnei rs1, cimm, target
  .if \cimm == -1
    .insn b 0x63, 3, \rs1, x0, \target
  .else
    .insn b 0x63, 3, \rs1, x\cimm, \target
  .endif
.endm

// Zvabd funct6: vabd=0x15, vabdu=0x16, vwabda=0x3D, vwabdau=0x3E.
// Zvabd funct3: OPMVV=2 and OPMVX=6 for vabd/vabdu, OPIVV=0 and OPIVX=4 for vwabda/vwabdau.
// Operand order is vd, vs2, vs1/rs1, with an optional trailing v0.t that clears vm.
// `.insn r` rejects vector register names for OP-V, so resolve each operand to its
// 5-bit field value and emit the encoding directly.
.macro ZVABD_VREG out, r
  .set \out, -1
  .irp i,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31
    .ifc "\r","v\i"
      .set \out, \i
    .endif
  .endr
  .if \out < 0
    .error "Zvabd: expected a vector register, got \r"
  .endif
.endm

.macro ZVABD_XREG out, r
  .set \out, -1
  .irp i,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31
    .ifc "\r","x\i"
      .set \out, \i
    .endif
  .endr
  .if \out < 0
    .error "Zvabd: expected an integer register, got \r"
  .endif
.endm

.macro ZVABD_VM out, m
  .set \out, 1
  .ifc "\m","v0.t"
    .set \out, 0
  .endif
.endm

.macro ZVABD_WORD funct6, funct3, vd, vs2, op1, vm
  .word ((\funct6) << 26) | ((\vm) << 25) | ((\vs2) << 20) | ((\op1) << 15) | ((\funct3) << 12) | ((\vd) << 7) | 0x57
.endm

.macro vabd.vv vd, vs2, vs1, m=
  ZVABD_VREG _zvabd_vd, \vd
  ZVABD_VREG _zvabd_vs2, \vs2
  ZVABD_VREG _zvabd_op1, \vs1
  ZVABD_VM _zvabd_vm, \m
  ZVABD_WORD 0x15, 2, _zvabd_vd, _zvabd_vs2, _zvabd_op1, _zvabd_vm
.endm

.macro vabd.vx vd, vs2, rs1, m=
  ZVABD_VREG _zvabd_vd, \vd
  ZVABD_VREG _zvabd_vs2, \vs2
  ZVABD_XREG _zvabd_op1, \rs1
  ZVABD_VM _zvabd_vm, \m
  ZVABD_WORD 0x15, 6, _zvabd_vd, _zvabd_vs2, _zvabd_op1, _zvabd_vm
.endm

.macro vabdu.vv vd, vs2, vs1, m=
  ZVABD_VREG _zvabd_vd, \vd
  ZVABD_VREG _zvabd_vs2, \vs2
  ZVABD_VREG _zvabd_op1, \vs1
  ZVABD_VM _zvabd_vm, \m
  ZVABD_WORD 0x16, 2, _zvabd_vd, _zvabd_vs2, _zvabd_op1, _zvabd_vm
.endm

.macro vabdu.vx vd, vs2, rs1, m=
  ZVABD_VREG _zvabd_vd, \vd
  ZVABD_VREG _zvabd_vs2, \vs2
  ZVABD_XREG _zvabd_op1, \rs1
  ZVABD_VM _zvabd_vm, \m
  ZVABD_WORD 0x16, 6, _zvabd_vd, _zvabd_vs2, _zvabd_op1, _zvabd_vm
.endm

.macro vwabda.vv vd, vs2, vs1, m=
  ZVABD_VREG _zvabd_vd, \vd
  ZVABD_VREG _zvabd_vs2, \vs2
  ZVABD_VREG _zvabd_op1, \vs1
  ZVABD_VM _zvabd_vm, \m
  ZVABD_WORD 0x3D, 0, _zvabd_vd, _zvabd_vs2, _zvabd_op1, _zvabd_vm
.endm

.macro vwabda.vx vd, vs2, rs1, m=
  ZVABD_VREG _zvabd_vd, \vd
  ZVABD_VREG _zvabd_vs2, \vs2
  ZVABD_XREG _zvabd_op1, \rs1
  ZVABD_VM _zvabd_vm, \m
  ZVABD_WORD 0x3D, 4, _zvabd_vd, _zvabd_vs2, _zvabd_op1, _zvabd_vm
.endm

.macro vwabdau.vv vd, vs2, vs1, m=
  ZVABD_VREG _zvabd_vd, \vd
  ZVABD_VREG _zvabd_vs2, \vs2
  ZVABD_VREG _zvabd_op1, \vs1
  ZVABD_VM _zvabd_vm, \m
  ZVABD_WORD 0x3E, 0, _zvabd_vd, _zvabd_vs2, _zvabd_op1, _zvabd_vm
.endm

.macro vwabdau.vx vd, vs2, rs1, m=
  ZVABD_VREG _zvabd_vd, \vd
  ZVABD_VREG _zvabd_vs2, \vs2
  ZVABD_XREG _zvabd_op1, \rs1
  ZVABD_VM _zvabd_vm, \m
  ZVABD_WORD 0x3E, 4, _zvabd_vd, _zvabd_vs2, _zvabd_op1, _zvabd_vm
.endm

// Zimt: gentag, addtag and checktag are MOP.RR.1 encodings and settag is a MOP.RR.0
// encoding. imm4 (0-15) occupies bits 23:20, the rs2 field with bit 24 = 0.
.macro gentag rd
  .insn r 0x73, 4, 0x43, \rd, x0, x0
.endm

.macro addtag rd, rs1, imm4
  .insn r 0x73, 4, 0x43, \rd, \rs1, x\imm4
.endm

.macro checktag rs1, imm4
  .insn r 0x73, 4, 0x43, x0, \rs1, x\imm4
.endm

.macro settag rs1, imm4
  .insn r 0x73, 4, 0x41, x0, \rs1, x\imm4
.endm

// Zimt, Svatag and Smvatag CSRs. The draft specification does not allocate their
// addresses yet: these are the placeholders of the Sail reference model
// (sail-riscv-wsxarcher, zimt_regs.sail).
// Zimt tag generation exclusion masks, low (0) and high (1) halves
#define CSR_MMTAGEXCLUDE0    0x7C0
#define CSR_MMTAGEXCLUDE1    0x7C1
#define CSR_MENVMTAGEXCLUDE0 0x7C2
#define CSR_MENVMTAGEXCLUDE1 0x7C3
#define CSR_SENVMTAGEXCLUDE0 0x5C0
#define CSR_SENVMTAGEXCLUDE1 0x5C1
#define CSR_HENVMTAGEXCLUDE0 0x6C0
#define CSR_HENVMTAGEXCLUDE1 0x6C1
// Smvatag and Svatag virtually indexed tag table (VITT) bases
#define CSR_MVITT            0x7C4
#define CSR_SVITTS           0x5C2
#define CSR_SVITTU           0x5C3
#define CSR_VSVITTS          0x6C2
#define CSR_VSVITTU          0x6C3

// Zimt PTE.MTAG, a bit of first-stage leaf PTEs: with X = 0 the page is a tagged-data
// page, with X = 1 a tagcheck-exempt code page. The draft specification does not
// allocate it yet: bit 58 is the placeholder of the Sail reference model (vmem_pte.sail),
// the highest bit that no ratified extension uses (Svrsw60t59b has bits 60:59).
#define PTE_MTAG             (1 << 58)

// Zimt and Svatag: mstateen0.MT gates the S-level and H-level Zimt and Svatag CSRs below
// M-mode, and hstateen0.MT the S-level ones in VS-mode. The draft specification does not
// fix its position yet: bit 53 is the placeholder of the Sail reference model
// (stateen_regs.sail), the next free bit of the upper half, which mstateen0 allocates
// downwards from bit 63 to state that U-mode cannot access.
#define MSTATEEN0_MT         (1 << 53)
#define HSTATEEN0_MT         (1 << 53)

#endif

#endif
