; Gold Eagle Monitor v5 - 2716 at 0000, RAM 1000-1FFF, RX 6000, TX 7000,
; status 8000 (TBRE=D2), 1200 baud. RX interrupt (IM1) ring buffer 1E00,
; head 1F00 tail 1F01, stack top 2000.
; Commands: D<addr> dump 256, E<addr> enter hex bytes separated by space,
; '.' or CR ends enter, G<addr> go, T RAM test, ? command list.
; Example: E1000 AA BB .  then D1000
; Hand-assembled by build-monitor.py. v3 bench-proven; v4 CR-enter and
; v5 banner/? help not yet bench-tested.
        ORG 0000h
        DI
        LD SP,2000h
        LD BC,8CA0h     ; ~1s power-stable delay at 944kHz
dly:    DEC BC
        LD A,B
        OR C
        JR NZ,dly
        IM 1
        XOR A
        LD (1F00h),A    ; head
        LD (1F01h),A    ; tail
        LD A,(6000h)    ; clear DR
        EI
        LD HL,msg
        CALL puts
prompt: CALL crlf
        LD A,'>'
        CALL putc
        CALL getc
        CALL putc
        CP '?'
        JR Z,help
        AND 0DFh
        CP 'D'
        JR Z,dump
        CP 'E'
        JR Z,enter
        CP 'G'
        JR Z,go
        CP 'T'
        JR Z,test
        JR prompt
help:   LD HL,helpmsg
        CALL puts
        JP prompt
; (handler at 0038h, RETN at 0066h - see builder)
dump:   CALL gethex4
        LD B,16
dline:  CALL crlf
        LD A,H
        CALL puthex
        LD A,L
        CALL puthex
        LD A,' '
        CALL putc
        LD C,16
dbyte:  LD A,(HL)
        CALL puthex
        LD A,' '
        CALL putc
        INC HL
        DEC C
        JR NZ,dbyte
        DJNZ dline
        JP prompt
enter:  CALL gethex4
eloop:  CALL getc       ; peek first char of each byte
        CALL putc
        CP '.'
        JR Z,edone
        CP ' '
        JR Z,eloop
        CP 0Dh
        JR Z,edone
        CALL nibconv    ; first nibble already in A
        SLA A
        SLA A
        SLA A
        SLA A
        LD B,A
        CALL getnib
        OR B
        LD (HL),A
        INC HL
        JR eloop
edone:  JP prompt
go:     CALL gethex4
        JP (HL)
test:   LD DE,0         ; error count
        LD A,0AAh
        LD (1F02h),A
        CALL tpass
        LD A,55h
        LD (1F02h),A
        CALL tpass
        CALL crlf
        LD A,D
        CALL puthex
        LD A,E
        CALL puthex
        JP prompt
tpass:  LD HL,1000h
        LD BC,0E00h
tloop:  LD A,(1F02h)
        LD (HL),A
        CP (HL)
        JR Z,tok
        INC DE
tok:    INC HL
        DEC BC
        LD A,B
        OR C
        JR NZ,tloop
        RET
getc:   PUSH HL
gwait:  LD A,(1F01h)
        LD L,A
        LD A,(1F00h)
        CP L
        JR Z,gwait
        LD H,1Eh
        LD A,(HL)
        PUSH AF
        LD A,L
        INC A
        LD (1F01h),A
        POP AF
        POP HL
        RET
putc:   PUSH AF
pwait:  LD A,(8000h)
        BIT 2,A
        JR Z,pwait
        POP AF
        LD (7000h),A
        RET
puts:   LD A,(HL)
        OR A
        RET Z
        CALL putc
        INC HL
        JR puts
crlf:   LD A,0Dh
        CALL putc
        LD A,0Ah
        JP putc
puthex: PUSH AF
        RRCA
        RRCA
        RRCA
        RRCA
        CALL nibout
        POP AF
nibout: AND 0Fh
        ADD A,'0'
        CP '9'+1
        JR C,nout
        ADD A,7
nout:   JP putc
getnib: CALL getc
        CALL putc
nibconv: CP 'a'
        JR C,gn1
        SUB 20h
gn1:    SUB '0'
        CP 10
        RET C
        SUB 7
        AND 0Fh
        RET
gethex2: CALL getnib
        SLA A
        SLA A
        SLA A
        SLA A
        LD B,A
        CALL getnib
        OR B
        RET
gethex4: CALL gethex2
        LD H,A
        CALL gethex2
        LD L,A
        RET
msg:    DB 0Dh,0Ah,"GOLD EAGLE MONITOR V5",0Dh,0Ah
        DB "github.com/Kris-Sekula/comrex-gold-eagle-sbc",0Dh,0Ah
        DB "type ? for commands",0Dh,0Ah,0
helpmsg: DB 0Dh,0Ah,"D<addr> dump 256 bytes",0Dh,0Ah
        DB "E<addr> enter hex bytes, . or CR ends",0Dh,0Ah
        DB "G<addr> go",0Dh,0Ah
        DB "T RAM test 1000-1DFF",0Dh,0Ah
        DB "? this list",0Dh,0Ah,0
