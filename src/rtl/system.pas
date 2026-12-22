{ ==============================================================================
  KERNEL SAFIRA — SYSTEM.PAS (Bare-Metal Minimal RTL)
  ==============================================================================
  Why is this file required?

  Normally, Free Pascal (FPC) links against its standard Run-Time Library (RTL),
  which calls Windows APIs (e.g. Kernel32.dll) or Linux POSIX syscalls
  (sys_write, sys_mmap, sys_exit).

  In bare-metal OS development, no host OS exists — WE are the OS.

  Compiling with '-Us':
    1. Tells FPC we are compiling our own root 'System' unit.
    2. Removes all host OS dependencies.
    3. Provides only the primitive types and compiler hooks required by FPC
       to emit valid x86_64 code.
  ============================================================================== }

unit system;

{$MODE FPC}

interface

type
  { ============================================================================
    BASIC ARCHITECTURE INTEGER TYPES
    ============================================================================
    Note: 'Byte' (unsigned 8-bit), 'Word' (unsigned 16-bit), 'Char' (8-bit
    character), and 'Boolean' are built into FPC. Below are the derived types
    expected from the System unit:
    ============================================================================ }
  cardinal = 0..$FFFFFFFF;          { Unsigned 32-bit integer }
  hresult  = cardinal;             { Standard call return code }
  dword    = cardinal;             { Double Word (unsigned 32-bit) }
  integer  = longint;              { Default signed 32-bit integer }

  { Fixed-width types used by Pascal code emitted from DelSafe }
  Int8     = ShortInt;
  Int16    = SmallInt;
  Int32    = LongInt;
  UInt8    = Byte;
  UInt16   = Word;
  UInt32   = DWord;
  UInt64   = QWord;
  PtrUInt  = QWord;
  PtrInt   = Int64;
  SizeUInt = PtrUInt;
  SizeInt  = PtrInt;

  { ============================================================================
    PRIMITIVE POINTER TYPES
    Pointers allow direct access to physical memory (e.g. 0xB8000 for VGA).
    ============================================================================ }
  pchar    = ^char;                { Pointer to char (C-style ASCII strings) }
  ppchar   = ^pchar;               { Pointer to PChar (used by ^CStr) }
  pword    = ^word;                { Pointer to 16-bit Word (VGA text buffer) }
  pbyte    = ^byte;                { Pointer to Byte (raw byte buffers) }
  pdword   = ^dword;               { Pointer to 32-bit DWord }
  pqword   = ^qword;               { Pointer to 64-bit QWord }
  ppointer = ^pointer;             { Pointer to pointer (double pointer) }

  PInt8    = ^Int8;
  PInt16   = ^Int16;
  PInt32   = ^Int32;
  PInt64   = ^Int64;
  PUInt8   = ^UInt8;
  PUInt16  = ^UInt16;
  PUInt32  = ^UInt32;
  PUInt64  = ^UInt64;
  PPtrUInt = ^PtrUInt;
  PPtrInt  = ^PtrInt;
  PBoolean = ^Boolean;
  PSingle  = ^Single;
  PDouble  = ^Double;

  { ============================================================================
    INTERNAL STRUCTURES REQUIRED BY THE FPC 3.2+ PARSER
    Even though the kernel does not use RTTI or try/except exceptions yet, the
    FPC 3.2.x parser checks for these declarations when loading dependent units.
    ============================================================================ }
  TTypeKind = (tkUnknown, tkInteger, tkChar, tkEnumeration, tkFloat,
               tkSet, tkMethod, tkSString, tkLString, tkAString,
               tkWString, tkVariant, tkArray, tkRecord, tkInterface,
               tkClass, tkObject, tkWChar, tkBool, tkInt64, tkQWord,
               tkDynArray, tkInterfaceRaw, tkProcVar, tkUString,
               tkUChar, tkHelper, tkFile, tkClassRef, tkPointer);

  { Jump buffer structure (setjmp / longjmp) }
  jmp_buf = packed record
    rbx, rbp, r12, r13, r14, r15, rsp, rip: QWord;
  end;

  Pjmp_buf = ^jmp_buf;
  PExceptAddr = ^TExceptAddr;

  { Exception address handler record }
  TExceptAddr = record
    buf: Pjmp_buf;
    next: PExceptAddr;
    frametype: LongInt;
  end;

  { Globally unique identifier (GUID) record }
  PGuid = ^TGuid;
  TGuid = packed record
    Data1: DWord;
    Data2: word;
    Data3: word;
    Data4: array [0..7] of byte;
  end;

function Chr(B: Byte): Char;
procedure fpc_zeromem(p: Pointer; len: PtrUInt); compilerproc;
procedure FillChar(var x; count: PtrInt; value: Byte);

implementation

function Chr(B: Byte): Char;
begin
  Chr := Char(B);
end;

procedure fpc_zeromem(p: Pointer; len: PtrUInt); [public, alias: 'FPC_ZEROMEM']; compilerproc;
var
  pb: PByte;
  i: PtrUInt;
begin
  if (p = nil) or (len = 0) then Exit;
  pb := PByte(p);
  i := 0;
  while i < len do
  begin
    pb[i] := 0;
    i := i + 1;
  end;
end;

procedure FillChar(var x; count: PtrInt; value: Byte);
var
  pb: PByte;
  i: PtrInt;
begin
  if count <= 0 then Exit;
  pb := PByte(@x);
  i := 0;
  while i < count do
  begin
    pb[i] := value;
    i := i + 1;
  end;
end;

end.
