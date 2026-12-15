# Guia de Experimentos e Estudo Prtico

A melhor forma de aprender Sistemas Operacionais  **alterar o cdigo, quebrar algo e ver o resultado imediato no emulador**!

Abaixo esto 4 experimentos prticos que voc pode realizar agora mesmo no cdigo do **Kernel Safira** para consolidar o seu aprendizado.

---

## Experimento 1: Personalizar Cores e Criar uma Moldura na Tela

**Objetivo:** Praticar a escrita direta na memria de vdeo VGA (`0xB8000`) manipulando matrizes e atributos de cor.

### O que fazer:
Abra o arquivo [kernel.pas](file:///C:/Users/Pichau/Documents/Kernel_Safira/src/kernel.pas) e crie um procedimento para desenhar uma caixa na tela usando caracteres ASCII especiais de moldura:

```pascal
procedure DrawBox(x1, y1, x2, y2: integer; fg, bg: byte);
var
  x, y: integer;
begin
  ConsoleSetColor(fg, bg);
  // Desenhar linhas horizontais
  for x := x1 to x2 do
  begin
    // Voc pode usar o caractere '-' ou cdigos ASCII estendidos como #205
    // diretamente com ConsoleWriteChar ou alterando VGA_Buffer
  end;
end;
```

Voc tambm pode alterar a cor padro do sistema em [console.pas](file:///C:/Users/Pichau/Documents/Kernel_Safira/src/drivers/console.pas) na procedure `ConsoleInit`:
```pascal
// Tente fundo preto com texto verde brilhante (Estilo Matrix):
ConsoleSetColor(COLOR_LIGHT_GREEN, COLOR_BLACK);
```

Depois de salvar, compile e rode no PowerShell:
```powershell
.\scripts\run.ps1
```

---

## Experimento 2: Criar a funo `ConsoleWriteInt` (Imprimir Nmeros Decimais)

**Objetivo:** Entender manipulao de inteiros sem biblioteca padro (sem funes prontas como `IntToStr`).

### Como implementar:
No arquivo [console.pas](file:///C:/Users/Pichau/Documents/Kernel_Safira/src/drivers/console.pas), adicione a funo para converter um nmero inteiro positivo em caracteres ASCII:

```pascal
procedure ConsoleWriteInt(val: QWord);
var
  buf: array[0..20] of Char;
  i, j: integer;
  temp: Char;
begin
  if val = 0 then
  begin
    ConsoleWriteChar('0');
    Exit;
  end;

  i := 0;
  while val > 0 do
  begin
    buf[i] := Char(48 + (val mod 10)); // 48  o cdigo ASCII do '0'
    val := val div 10;
    Inc(i);
  end;

  // Inverter a ordem dos dgitos
  for j := 0 to (i div 2) - 1 do
  begin
    temp := buf[j];
    buf[j] := buf[i - 1 - j];
    buf[i - 1 - j] := temp;
  end;
  buf[i] := #0;

  ConsoleWriteStr(@buf[0]);
end;
```

No esquea de adicionar `procedure ConsoleWriteInt(val: QWord);` na seo `interface` do `console.pas` e testar chamando-a no `kernel.pas`!

---

## Experimento 3: Inspecionar o Binrio com as Ferramentas do MSYS2

**Objetivo:** Ver o que o compilador e o linker realmente geraram no disco.

Abra o seu terminal PowerShell e execute estes comandos:

### 1. Inspecionar as sees do ELF:
```powershell
& "C:\msys64\ucrt64\bin\x86_64-elf-objdump.exe" -h "C:\Users\Pichau\Documents\Kernel_Safira\build\kernel64.elf"
```
Voc ver a tabela de sees:
* `.text` comeando exatamente em `0x00100000` (1 MB).
* O tamanho de cada seo em bytes.

### 2. Ver a Tabela de Smbolos (Onde cada funo est):
```powershell
& "C:\msys64\ucrt64\bin\x86_64-elf-objdump.exe" -t "C:\Users\Pichau\Documents\Kernel_Safira\build\kernel64.elf" | Select-String "kmain|_start"
```
Voc ver que `_start` e `kmain` possuem endereos fsicos fixos calculados pelo script de linkagem!

### 3. Ver o cdigo de mquina desmontado (Disassembly):
```powershell
& "C:\msys64\ucrt64\bin\x86_64-elf-objdump.exe" -d "C:\Users\Pichau\Documents\Kernel_Safira\build\kernel64.elf" | Select-Object -First 60
```
Voc ver as instrues em Assembly exatas que o processador ir executar!

---

## Experimento 4: Medir o Tempo com a Instruo `rdtsc` da CPU

**Objetivo:** Entender como a CPU conta ciclos de clock em Assembly embutido no Pascal.

A arquitetura x86 possui uma instruo chamada `rdtsc` (Read Time-Stamp Counter) que l o nmero de ciclos de clock que o processador executou desde que foi ligado.

No arquivo [kernel.pas](file:///C:/Users/Pichau/Documents/Kernel_Safira/src/kernel.pas), voc pode criar uma funo:

```pascal
function ReadCPUClockCycles: QWord;
var
  lowPart, highPart: DWord;
begin
  asm
    rdtsc
    mov lowPart, eax
    mov highPart, edx
  end;
  ReadCPUClockCycles := (QWord(highPart) shl 32) or QWord(lowPart);
end;
```

E no `kmain`:
```pascal
ConsoleWriteStr(' Ciclos de clock da CPU : ');
ConsoleWriteHex(ReadCPUClockCycles);
ConsoleWriteLn('');
```

Compile e veja o valor mudando a cada execuo!
