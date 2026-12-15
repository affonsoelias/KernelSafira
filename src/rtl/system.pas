{ ==============================================================================
  KERNEL SAFIRA — SYSTEM.PAS (Bare-Metal Minimal RTL)
  ==============================================================================
  Por que este arquivo  fundamental?

  Em circunstncias normais, o compilador Free Pascal (FPC) inclui a biblioteca
  de execuo padro (RTL - Run-Time Library). Essa biblioteca tenta chamar funes
  da API do Windows (como Kernel32.dll) ou chamadas de sistema do Linux (syscalls
  POSIX como sys_write, sys_mmap, sys_exit).

  No desenvolvimento de sistemas operacionais "Bare-Metal" (direto no hardware),
  essas bibliotecas no existem, pois NS somos o sistema operacional!

  Quando usamos o parmetro '-Us' no Free Pascal:
    1. O compilador entende que estamos compilando a nossa prpria unidade 'System'.
    2. Ela no depende de nenhum sistema hospedeiro.
    3. Ela fornece apenas as definies de tipos primitivos e estruturas que a
       rvore de sintaxe interna do compilador FPC exige para gerar cdigo vlido.
  ============================================================================== }

unit system;

{$MODE FPC}

interface

type
  { ============================================================================
    TIPOS INTEIROS BSICOS DA ARQUITETURA
    ============================================================================
    Nota: Tipos como 'Byte' (8-bit sem sinal), 'Word' (16-bit sem sinal),
    'Char' (caractere de 8-bit) e 'Boolean' so tipos primitivos embutidos no FPC.
    Definimos aqui os tipos derivados que o compilador busca na unidade System:
    ============================================================================ }
  cardinal = 0..$FFFFFFFF;          { Inteiro de 32 bits sem sinal }
  hresult  = cardinal;             { Cdigo de retorno padro de chamada }
  dword    = cardinal;             { Double Word (32 bits sem sinal) }
  integer  = longint;              { Inteiro assinado padro de 32 bits }

  { Tipos de largura fixa usados pelo cdigo Pascal gerado pelo DelSafe }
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
    PONTEIROS PARA TIPOS PRIMITIVOS
    Ponteiros permitem acessar a memria fsica diretamente (ex: 0xB8000 para VGA).
    ============================================================================ }
  pchar    = ^char;                { Ponteiro para caractere (strings ASCII estilo C) }
  ppchar   = ^pchar;               { Ponteiro para PChar (usado por ^CStr) }
  pword    = ^word;                { Ponteiro para Word de 16 bits (usado no buffer VGA) }
  pbyte    = ^byte;                { Ponteiro para Byte (acesso a buffers de dados brutos) }
  pdword   = ^dword;               { Ponteiro para 32-bit dword }
  pqword   = ^qword;               { Ponteiro para 64-bit qword }
  ppointer = ^pointer;             { Ponteiro para ponteiro (ponteiro duplo) }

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
    ESTRUTURAS INTERNAS EXIGIDAS PELO PARSER DO FPC 3.2+
    Mesmo que o nosso kernel simples no use RTTI (Informaes de Tipo em Tempo de
    Execuo) ou Excees completas com try/except por enquanto, o parser interno do
    FPC 3.2.x valida a presena destas declaraes ao carregar units dependentes.
    ============================================================================ }
  TTypeKind = (tkUnknown, tkInteger, tkChar, tkEnumeration, tkFloat,
               tkSet, tkMethod, tkSString, tkLString, tkAString,
               tkWString, tkVariant, tkArray, tkRecord, tkInterface,
               tkClass, tkObject, tkWChar, tkBool, tkInt64, tkQWord,
               tkDynArray, tkInterfaceRaw, tkProcVar, tkUString,
               tkUChar, tkHelper, tkFile, tkClassRef, tkPointer);

  { Estrutura do buffer de salto (setjmp / longjmp) }
  jmp_buf = packed record
    rbx, rbp, r12, r13, r14, r15, rsp, rip: QWord;
  end;

  Pjmp_buf = ^jmp_buf;
  PExceptAddr = ^TExceptAddr;

  { Estrutura do manipulador de endereos de exceo }
  TExceptAddr = record
    buf: Pjmp_buf;
    next: PExceptAddr;
    frametype: LongInt;
  end;

  { Estrutura de identificador nico global (GUID) }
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
