# Guia de Marca — Sábio de Arton

Guia rápido de uso da identidade visual do aplicativo **Sábio de Arton** (assistente tático e criador de heróis para Tormenta 20).

---

## 1. Conceito & Construção

- **Símbolo (Tomo-Bússola):** um grimório aberto em ângulos exatos de **30°** coroado por um ponteiro de bússola em chevron (**60°** externo / **30°** interno).
- **Geometria:** 15 pontos vetoriais puros, 100/100 no `svg_audit.py`, sem filtros, gradientes ou linhas finas.
- **Corte para tamanhos pequenos (`sabio-symbol-small.svg`):** fenda central ampliada (24 unidades) para leitura nítida em 16 px–24 px (favicons e badges).

---

## 2. Paleta Oficial & Regras de Contraste

| Nome | HEX | RGB | Uso Principal | Contraste |
| :--- | :--- | :--- | :--- | :--- |
| **Carmesim Arton** | `#B3121F` | `179, 18, 31` | Grimório no modo claro, app bar clara, destaques | `6.7 : 1` sobre `#FFFFFF` (AA+) |
| **Bordô Escuro** | `#6E1423` | `110, 20, 35` | Fundo principal do App Icon e modo escuro | `11.6 : 1` com `#FFFFFF` (AAA) |
| **Ouro de Arton** | `#F2C230` | `242, 194, 48` | Bússola-guia e acento **exclusivamente em fundos escuros** | `7.4 : 1` sobre `#6E1423` (AAA) |
| **Obsidiana** | `#1C1618` | `28, 22, 24` | Bússola-guia e tipografia principal no modo claro | `17.8 : 1` sobre `#FFFFFF` (AAA) |
| **Branco Puro** | `#FFFFFF` | `255, 255, 255` | Grimório e texto principal sobre `#6E1423` / `#B3121F` | `11.6 : 1` sobre `#6E1423` (AAA) |

> **Regra de ouro do `#F2C230`:** nunca use o Ouro de Arton diretamente sobre fundo branco (`1.6 : 1`, falha em acessibilidade). Sobre fundos claros, a bússola assume **Obsidiana `#1C1618`** e o grimório assume **Carmesim `#B3121F`**.

---

## 3. Área de Proteção & Tamanhos Mínimos

- **Área de proteção (clear space):** mantenha uma margem livre mínima equivalente à largura da fenda central (`1x` = ~10% da largura do símbolo) em todos os lados.
- **Tamanho mínimo do símbolo isolado:** `16 px` digital (usando `sabio-symbol-small.svg`) / `8 mm` impresso.
- **Tamanho mínimo do lockup horizontal:** `140 px` de largura digital / `30 mm` impresso.

---

## 4. O que NÃO fazer

- Não aplicar sombras projetadas, brilhos externos (glow) ou gradientes sobre o símbolo.
- Não distorcer a proporção (`aspect ratio`) nem girar a bússola (ela aponta sempre para o norte).
- Não usar o dourado `#F2C230` sobre fundo branco ou cinza claro.
- Não alterar as cores internas fora das versões aprovadas (modo claro, modo escuro, preto, branco ou monocromático carmesim/bordô).

---

## 5. Arquivos Entregues

```text
assets/branding/                         # Runtime do app Flutter (~4.5 KB)
├── sabio-symbol-light.svg               # Símbolo colorido (fundos claros)
├── sabio-symbol-dark.svg                # Símbolo colorido (fundos escuros)
├── sabio-lockup-horizontal-light.svg
├── sabio-lockup-horizontal-dark.svg
├── sabio-lockup-stacked-light.svg
└── sabio-lockup-stacked-dark.svg

documentation/Branding/                  # Kit completo (fora do bundle do app)
├── BRAND_GUIDELINES.md                  # Este guia
├── presentation-board.html              # Prancha de apresentação com mockups
├── svg/                                 # Mestres vetoriais + corte 16px + tiles
├── png/                                 # PNGs 1024 px usados pelo flutter_launcher_icons
├── store/                               # Assets Google Play (512x512 e Feature Graphic 1024x500)
└── icons/                               # Monocromáticos, favicon.ico, PWA 192/512, webmanifest
```

> **Nota sobre tipografia dos lockups:** os arquivos `sabio-lockup-*.svg` usam texto vetorial vivo (`Inter` / sans-serif geométrica) para facilitar ajustes no app. Antes de enviar para gráfica, corte ou bordado, abra no Inkscape/Figma e converta o texto em curvas (`Path > Object to Path`).

---

## 6. Integração Rápida no Flutter

1. No `pubspec.yaml` (já configurado):
   ```yaml
   flutter:
     assets:
       - assets/branding/
   ```
2. Exiba dentro do app com `flutter_svg`:
   ```dart
   SvgPicture.asset(
     isDark
         ? 'assets/branding/sabio-symbol-dark.svg'
         : 'assets/branding/sabio-symbol-light.svg',
     width: 40,
   )
   ```
3. Para regenerar os ícones nativos de Android e Web quando precisar:
   ```bash
   dart run flutter_launcher_icons
   ```
