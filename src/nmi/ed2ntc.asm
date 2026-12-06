; note about everdrive's fifo queue

; sta, lda, cmp, or any operation that puts $40F0 or $C0F0 on the
; address bus will be interpreted the same by the everdrive.
; for example the following all have the same effect of transferring a byte to
; the fifo queue:
;
; lda $01
; sta $40F0
;
; lda $01
; sta $C0F0
;
; lda $01
; lda $40F0
;
; lda $01
; lda $C0F0
;
; lda $01
; and $C0F0
;
; etc...

; FIFO_DATA reads unpredictable value when FIFO_STATUS bit 7 is set
FIFO_DATA       = $40F0
FIFO_STATUS     = $40F1

CMD_SEND_V5_SLICE       = $43
CMD_SET_SEED            = $50
CMD_SET_PLAYER_TAG      = $51
CMD_SEND_INPUT          = $52

SLICE_SIZE              = $34           ; 52 bytes
SLICE_HEADER_HI         = $A5
SLICE_HEADER_LO         = $5A
SLICE_FOOTER_HI         = $5A
SLICE_FOOTER_LO         = $A5

V5_SLICE_STATE          = $00
V5_SLICE_FIELD          = $01

ED_IDLE_TIMEOUT         = 60

messageHeader:
        ; $2B = "+". $22 = CMD_USB_WR
        .byte   $2B, $2B ^ $FF, $22, $22 ^ $FF

; Wait until FPGA FIFO has a byte ready for CPU (bit 7 clear) and read it
readFifoByte:
        lda     FIFO_STATUS
        bmi     readFifoByte
        lda     FIFO_DATA
        rts

; ---------------------------------------------------------------------------
; Poll EverDrive FIFO once per frame (outside NMI) and dispatch command:
;   $43 CMD_SEND_V5_SLICE  -> send 52-byte V5 slice packet
;   $50 CMD_SET_SEED       -> read 3 seed bytes & reset to seed level menu
;   $51 CMD_SET_PLAYER_TAG -> read 1 tile ID byte into everdrivePlayerId
;   $52 CMD_SEND_INPUT     -> read 1 controller byte into cachedInputFromEverdrive
; ---------------------------------------------------------------------------
sendNTCData:
        lda     FIFO_STATUS
        bmi     @idle                   ; FIFO_IDLE ($C1) or open bus ($FF)
        lsr     a
        bcc     @idle                   ; EMU_UNKNOWN ($40) or idle ($x0)

        lda     #ED_IDLE_TIMEOUT
        sta     everdriveIdleTimer

        lda     FIFO_DATA
        cmp     #CMD_SEND_V5_SLICE
        beq     @sendV5Slice
        cmp     #CMD_SET_SEED
        bne     @checkPlayerTag
        jmp     readySeed

@checkPlayerTag:
        cmp     #CMD_SET_PLAYER_TAG
        bne     @checkSendInput
        jsr     readFifoByte
        sta     everdrivePlayerId
        rts

@checkSendInput:
        cmp     #CMD_SEND_INPUT
        bne     @ret
        jsr     readFifoByte
        sta     cachedInputFromEverdrive
        lda     #$01
        sta     cachedInputFlag
        rts

@idle:
        lda     everdriveIdleTimer
        beq     @ret
        dec     everdriveIdleTimer
        bne     @ret
        lda     #$00
        sta     everdrivePlayerId
@ret:
        rts

@sendV5Slice:
        ; EverDrive USB framing: 4-byte header + 16-bit LE payload length
        lda     messageHeader
        sta     FIFO_DATA
        lda     messageHeader+1
        sta     FIFO_DATA
        lda     messageHeader+2
        sta     FIFO_DATA
        lda     messageHeader+3
        sta     FIFO_DATA

        lda     #SLICE_SIZE             ; 52 bytes (16-bit LE)
        sta     FIFO_DATA
        lda     #$00
        sta     FIFO_DATA

        ; [0..1] HEADER: $A5, $5A
        lda     #SLICE_HEADER_HI
        sta     FIFO_DATA
        lda     #SLICE_HEADER_LO
        sta     FIFO_DATA

        ; [2..3] frameCounter (16-bit LE)
        lda     frameCounter
        sta     FIFO_DATA
        lda     frameCounter+1
        sta     FIFO_DATA

        ; [4] (ntcGameStart << 4) | gameMode
        lda     ntcGameStart
        asl
        asl
        asl
        asl
        ora     gameMode
        sta     FIFO_DATA

        ; [5] (gameModeState << 4) | playState
        lda     gameModeState
        asl
        asl
        asl
        asl
        ora     playState
        sta     FIFO_DATA

        ; [6] flags: bit 0 = palFlag, bit 1 = invisibleFlag, bit 2 = hideNextPiece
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

        ; [7] heldButtons_player1
        lda     heldButtons_player1
        sta     FIFO_DATA

        ; [8] frameType: $01 = field only during gameplay (gameMode == 4)
        ;     when vramRow < $14 and playState != $04
        lda     gameMode
        cmp     #$04
        bne     @sendState
        ldx     vramRow
        cpx     #$14
        bcs     @sendState
        lda     playState
        cmp     #$04
        beq     @sendState
        jmp     @sendField

@sendState:
        ; [8] frameType = V5_SLICE_STATE ($00)
        lda     #V5_SLICE_STATE
        sta     FIFO_DATA

        ; [9] rowY
        lda     rowY
        sta     FIFO_DATA
        ; [10..13] completedRow[0..3]
        lda     completedRow
        sta     FIFO_DATA
        lda     completedRow+1
        sta     FIFO_DATA
        lda     completedRow+2
        sta     FIFO_DATA
        lda     completedRow+3
        sta     FIFO_DATA
        ; [14..15] lines[0..1] (BCD LE)
        lda     lines
        sta     FIFO_DATA
        lda     lines+1
        sta     FIFO_DATA
        ; [16] levelNumber
        lda     levelNumber
        sta     FIFO_DATA
        ; [17..20] binScore[0..3] (32-bit LE)
        lda     binScore
        sta     FIFO_DATA
        lda     binScore+1
        sta     FIFO_DATA
        lda     binScore+2
        sta     FIFO_DATA
        lda     binScore+3
        sta     FIFO_DATA
        ; [21..25] nextPiece, currentPiece, tetriminoX, tetriminoY, autorepeatX
        lda     nextPiece
        sta     FIFO_DATA
        lda     currentPiece
        sta     FIFO_DATA
        lda     tetriminoX
        sta     FIFO_DATA
        lda     tetriminoY
        sta     FIFO_DATA
        lda     autorepeatX
        sta     FIFO_DATA
        ; [26..28] set_seed_input[0..2]
        lda     set_seed_input
        sta     FIFO_DATA
        lda     set_seed_input+1
        sta     FIFO_DATA
        lda     set_seed_input+2
        sta     FIFO_DATA
        ; [29] heartsAndReady
        lda     heartsAndReady
        sta     FIFO_DATA

        ; [30..49] 20 zero pad bytes
        ldx     #20
        lda     #$00
@padLoop:
        sta     FIFO_DATA
        dex
        bne     @padLoop
        jmp     @sendFooter

@sendField:
        ; [8] frameType = V5_SLICE_FIELD ($01)
        lda     #V5_SLICE_FIELD
        sta     FIFO_DATA
        ; [9] vramRow (0..19)
        stx     FIFO_DATA

        ; [10..49] 40 raw unpacked playfield bytes starting at multBy10Table[vramRow]
        ldy     multBy10Table,x
        .repeat 40, i
        lda     playfield+i,y
        sta     FIFO_DATA
        .endrepeat

@sendFooter:
        ; [50..51] FOOTER: $5A, $A5
        lda     #SLICE_FOOTER_HI
        sta     FIFO_DATA
        lda     #SLICE_FOOTER_LO
        sta     FIFO_DATA
        rts

readySeed:
        ; ignore if game is active
        lda     gameMode
        cmp     #$04
        bne     @setSeedAndReset

        ; maybe topped out
        lda     playState
        cmp     #$0A
        beq     @setSeedAndReset

        ; maybe in high score entry screen
        lda     gameModeState
        cmp     #$03
        beq     @setSeedAndReset

        ; drain the 3 seed bytes so FIFO never desyncs
        jsr     readFifoByte
        jsr     readFifoByte
        jsr     readFifoByte
        rts

@setSeedAndReset:
        ; clear stack
        ldx     #$FF
        txs

        ; level select
        lda     #$03
        sta     gameMode

        lda     #MODE_SEED
        sta     practiseType

        ; clear stale READY flag while preserving hearts count
        lda     heartsAndReady
        and     #$0F
        sta     heartsAndReady

        ; seed from controller
        jsr     readFifoByte
        sta     set_seed_input
        jsr     readFifoByte
        sta     set_seed_input+1
        jsr     readFifoByte
        sta     set_seed_input+2

        ; ready 18
        lda     #8
        sta     classicLevel

        ; line cap on
        lda     #1
        sta     linecapFlag

        ; default to classic level and double killscreen
        lda     #0
        sta     linecapHow
        sta     linecapWhen
        sta     levelControlMode

        ; level 39
        lda     #INITIAL_LINECAP_LEVEL
        sta     linecapLevel

        jmp     mainLoop

.assert SLICE_SIZE = 52, error, "SLICE_SIZE must be 52 bytes"
