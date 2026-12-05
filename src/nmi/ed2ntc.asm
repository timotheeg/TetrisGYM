EMU_UNKNOWN :=  $40
FIFO_PENDING := $41
FIFO_IDLE :=    $C1
CMD_SEND_V5_RAW := $45

V5_RAW_PAYLOAD_SIZE = $e1

; FIFO_DATA reads unpredictable value when FIFO_STATUS != FIFO_PENDING
FIFO_DATA :=    $40f0
FIFO_STATUS :=  $40f1

messageHeader:
        ; $2b = "+". $22 = CMD_USB_WR
        .byte   $2b, $2b ^ $ff, $22, $22 ^ $ff

receiveNTCRequest:
        lda     FIFO_STATUS
        cmp     #EMU_UNKNOWN
        beq     @ret
        cmp     #FIFO_IDLE
        beq     @ret
        lda     FIFO_DATA
        sta     ntcRequest
        jmp     receiveNTCRequest
@ret:   rts

; ---------------------------------------------------------------------------
; CMD_SEND_V5_RAW ($45): 225-byte unpacked V5 packet (~1,950 cycles total)
;   [0]        gameStart << 4 | gameMode
;   [1]        gameModeState << 4 | playState
;   [2]        flags (bit 0 = palFlag, bit 1 = invisibleFlag, bit 2 = hideNextPiece)
;   [3..22]    rowY, completedRow[4], lines[2], levelNumber, binScore[4],
;              nextPiece, currentPiece, tetriminoX, tetriminoY,
;              frameCounter[2], autorepeatX, heldButtons_player1
;   [23..222]  raw playfield $0400 (200 bytes)
;   [223..224] $55 $AA tail
; ---------------------------------------------------------------------------
sendNTCData:
        lda     ntcRequest
        cmp     #CMD_SEND_V5_RAW
        beq     sendNTCDataV5Raw
        rts

sendNTCDataV5Raw:
        lda     messageHeader
        sta     FIFO_DATA
        lda     messageHeader+1
        sta     FIFO_DATA
        lda     messageHeader+2
        sta     FIFO_DATA
        lda     messageHeader+3
        sta     FIFO_DATA

        lda     #V5_RAW_PAYLOAD_SIZE ; Length. 16 bit LE (225 bytes)
        sta     FIFO_DATA
        lda     #$00
        sta     FIFO_DATA

        ; [0] gameStart << 4 | gameMode
        lda     ntcGameStart
        asl
        asl
        asl
        asl
        ora     gameMode
        sta     FIFO_DATA

        ; [1] gameModeState << 4 | playState
        lda     gameModeState
        asl
        asl
        asl
        asl
        ora     playState
        sta     FIFO_DATA

        ; [2] flags: bit0=palFlag, bit1=invisibleFlag, bit2=hideNextPiece
        lda     #$00
        ldx     palFlag
        beq     :+
        ora     #$01
:       ldx     invisibleFlag
        beq     :+
        ora     #$02
:       ldx     hideNextPiece
        beq     :+
        ora     #$04
:       sta     FIFO_DATA

        ; [3..22] 20 zero-page state bytes
        ldy     #$00
@v5ZpLoop:
        ldx     v5ZeroPageBytes,y
        lda     $00,x
        sta     FIFO_DATA
        iny
        cpy     #v5ZeroPageBytesLength
        bne     @v5ZpLoop

        ; [23..222] raw playfield $0400 (200 bytes)
        ldy     #(256-20)       ; use offset to prevent needing cpy
@playfieldChunk:
        ldx     multBy10Table - (256-20),y
        lda     playfield,x
        sta     FIFO_DATA
        lda     playfield+1,x
        sta     FIFO_DATA
        lda     playfield+2,x
        sta     FIFO_DATA
        lda     playfield+3,x
        sta     FIFO_DATA
        lda     playfield+4,x
        sta     FIFO_DATA
        lda     playfield+5,x
        sta     FIFO_DATA
        lda     playfield+6,x
        sta     FIFO_DATA
        lda     playfield+7,x
        sta     FIFO_DATA
        lda     playfield+8,x
        sta     FIFO_DATA
        lda     playfield+9,x
        sta     FIFO_DATA
        lda     playfield+10,x
        sta     FIFO_DATA
        lda     playfield+11,x
        sta     FIFO_DATA
        lda     playfield+12,x
        sta     FIFO_DATA
        lda     playfield+13,x
        sta     FIFO_DATA
        lda     playfield+14,x
        sta     FIFO_DATA
        lda     playfield+15,x
        sta     FIFO_DATA
        lda     playfield+16,x
        sta     FIFO_DATA
        lda     playfield+17,x
        sta     FIFO_DATA
        lda     playfield+18,x
        sta     FIFO_DATA
        lda     playfield+19,x
        sta     FIFO_DATA
        iny
        iny
        bne     @playfieldChunk

        ; [223..224] $55 $AA tail
        lda     #$55
        sta     FIFO_DATA
        lda     #$AA
        sta     FIFO_DATA
        rts

; Only zero page values are valid
v5ZeroPageBytes:
        .byte   rowY
        .byte   completedRow
        .byte   completedRow+1
        .byte   completedRow+2
        .byte   completedRow+3
        .byte   lines
        .byte   lines+1
        .byte   levelNumber
        .byte   binScore
        .byte   binScore+1
        .byte   binScore+2
        .byte   binScore+3
        .byte   nextPiece
        .byte   currentPiece
        .byte   tetriminoX
        .byte   tetriminoY
        .byte   frameCounter
        .byte   frameCounter+1
        .byte   autorepeatX
        .byte   heldButtons_player1
v5ZeroPageBytesEnd:
v5ZeroPageBytesLength = v5ZeroPageBytesEnd-v5ZeroPageBytes
