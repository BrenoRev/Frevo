# Frevo — TAC, análise de fluxo de dados e otimização

Entrega 4. A AST tipada (`[TStmt]`) é traduzida para **código de três endereços** (TAC), o TAC é dividido em **blocos básicos** ligados num **grafo de fluxo de controle** (CFG), duas análises de fluxo de dados correm sobre o CFG e três otimizações usam o resultado delas. Um interpretador de TAC executa o código antes e depois da otimização, e os testes exigem que os dois deem o mesmo resultado do interpretador da AST.

```
AST tipada ──Lower.hs──▶ TAC ──CFG.hs──▶ blocos + CFG ──Liveness.hs / Optimize.hs──▶ TAC otimizado
     │                    │                                                            │
     ▼                    └──────────── TACInterpreter.hs (executa e conta instruções) ◀┘
 CodeGen.hs ──▶ Python
```

| Módulo | Conteúdo |
|---|---|
| `src/Frevo/TAC.hs` | Instruções, operandos, unidades, impressão, `instrDef`/`instrUses` |
| `src/Frevo/Lower.hs` | Tradução AST tipada → TAC |
| `src/Frevo/CFG.hs` | Líderes, blocos básicos, sucessores, alcançabilidade |
| `src/Frevo/Liveness.hs` | Análise de vivacidade (para trás) |
| `src/Frevo/Optimize.hs` | Propagação de constantes global (para frente), folding, código morto, código inalcançável |
| `src/Frevo/TACInterpreter.hs` | Executa TAC e conta as instruções executadas |
| `src/Frevo/Value.hs` | Valores e primitivas, compartilhados pelos dois interpretadores e pelo folding |

```sh
cabal run Frevo -- --tac examples/05_bloco.frevo          # TAC sem otimizar
cabal run Frevo -- --tac-opt examples/05_bloco.frevo      # TAC otimizado
cabal run Frevo -- --cfg examples/05_bloco.frevo          # blocos, sucessores e variáveis vivas
cabal run Frevo -- --run-tac-opt examples/05_bloco.frevo  # executa o TAC otimizado
cabal run Frevo -- --stats examples/05_bloco.frevo        # instruções antes e depois
```

## 1. O TAC

```
operando a ::= x.n | tn | constante
instrução  ::= x = a                 Copy
             | x = a op b            Bin      (op ∈ + - * / % == <= >= < >)
             | x = - a  |  x = nam a Neg, Not
             | x = [a₁, …, aₙ]       MkList
             | [x =] call f(a₁, …)   Call
             | L:  | goto L          Label, Goto
             | if a goto L           IfTrue
             | ifFalse a goto L      IfFalse
             | return [a]            Return
             | # posição             Mark
```

Cada instrução faz uma operação. `call` e a lista literal recebem n operandos, que é o `param x₁ … call f, n` do Aho com os `param` embutidos na chamada: o resultado é o mesmo e o código fica mais curto de ler.

`e` e `ou` não existem como `Bin`: o curto-circuito vira salto (§2). `Mark` não executa nada: guarda a posição do comando da Frevo, como a diretiva `.loc` do assembly, para o erro de execução sair com arquivo, linha e coluna. `Label` e `Mark` não contam nas medidas.

**Nomes sem colisão.** Um contador só gera temporários (`t5`), labels (`L7`) e o sufixo das variáveis do programa (`total.3`). Cada número sai uma vez no programa inteiro, e o ponto não pode aparecer num nome da Frevo, então temporário e variável nunca colidem. O teste `temporários, variáveis e labels nunca se repetem` confere isso no exemplo 04.

**Alfa-renomeação.** Cada declaração ganha um nome novo. O TAC não tem escopo de bloco, então sem isso o `x` de dentro de um `se` sobrescreveria o de fora. O nome só entra no escopo depois da expressão: em `Numero x = x + 1` dentro de um bloco, o `x` da direita é o de fora.

**Unidades.** Cada função vira uma unidade separada, com os parâmetros renomeados. O corpo só enxerga os parâmetros (regra da Entrega 3), então a unidade não tem variável livre e pode ser analisada e otimizada sozinha. O programa principal é outra unidade.

## 2. Tradução (`Lower.hs`)

Folhas (constante, variável, `[]`) viram operando direto. O resto é calculado num temporário novo (`lowerExpr`) ou direto na variável de destino (`lowerInto`), o que evita `t1 = a + b; x = t1` em toda atribuição.

| Construção | TAC |
|---|---|
| `x = a op b` | `x = a op b`, com os operandos traduzidos antes |
| `t = a e b` | `t = a; ifFalse t goto L; t = b; L:` |
| `t = a ou b` | `t = a; if t goto L; t = b; L:` |
| `se c então S₁ sinão S₂ cabousse` | `t = c; ifFalse t goto Lsinão; S₁; goto Lfim; Lsinão: S₂; Lfim:` |
| `enquanto c faça S cabousse` | `Lteste: t = c; ifFalse t goto Lfim; S; goto Lteste; Lfim:` |
| `pracada x em e faça S cabousse` | `r = e; n = quantoTem(r); i = 0; Lteste: ifFalse i < n goto Lfim; x = pega(r, i); S; Lpasso: i = i + 1; goto Lteste; Lfim:` |
| `poparrar` / `segue` | `goto Lfim` / `goto Lteste` (no `pracada`, `goto Lpasso`) |
| `aplica(e, f)` | o laço do `pracada` com `y = call f(x); t = call bota(t, y)` |
| `enxuga(e, v, f)` | o laço do `pracada` com `t = call f(t, x)` |
| `devolve e` | `return a` |
| função `Nadica` | o corpo termina em `return` |

Pontos que a tradução precisa preservar:

- **`e`/`ou` nunca escrevem direto na variável de destino.** Em `x = y e x`, escrever `y` em `x` antes de ler o segundo `x` mudaria o resultado. Por isso eles, `aplica` e `enxuga` sempre passam por um temporário novo.
- **`pracada` avalia a ruma uma vez.** Ela é copiada para um temporário antes do laço. Se o corpo reatribuir a variável (`xs = bota(xs, x)`), as voltas seguem na ruma original, como no interpretador.
- **`segue` do `pracada` vai para o incremento**, não para o teste; senão o índice não anda e o laço não termina.
- **`aplica` e `enxuga` viram laço com chamada direta.** A função é um nome conhecido na compilação, então o TAC não precisa de valor-função, *closure conversion* nem *lambda lifting*.
- **A condição do `enquanto` repete a marca do `enquanto`.** Ela roda de novo a cada volta, e sem a marca um erro nela apontaria o último comando do corpo.

**`Numero` sem limite.** O TAC herda o `Integer` do Haskell. O alvo de geração é o Python, que também tem inteiro sem limite; uma máquina alvo com inteiro de 64 bits precisaria de aritmética de precisão arbitrária ou de checagem de estouro.

## 3. Blocos básicos e CFG (`CFG.hs`)

Algoritmo dos líderes (Aho, seção 8.4): é líder a primeira instrução, todo `Label` e toda instrução logo depois de um salto (`goto`, `if`, `ifFalse`, `return`). Um bloco vai de um líder até antes do próximo.

Sucessores pelo fim do bloco: `goto L` → o bloco de L; `if`/`ifFalse` → o bloco de L e o seguinte; `return` → nenhum; qualquer outra → o seguinte. Os blocos ficam na ordem do código, porque o fim de um bloco sem salto cai no próximo; juntar os blocos devolve o código original.

## 4. Análise de vivacidade (`Liveness.hs`)

Uma variável está **viva** num ponto se algum caminho dali em diante a lê antes de escrevê-la. É a análise que diz qual atribuição é inútil.

| | |
|---|---|
| Direção | Para trás |
| Tipo | *May* (algum caminho) |
| Reticulado | (𝒫(Var), ⊆); junção ∪; base ∅ |
| Valor inicial | in[B] = ∅ para todo B; nada vive depois do fim da unidade |
| use[B] | variáveis lidas em B antes de qualquer escrita nelas em B |
| def[B] | variáveis escritas em B |
| Transferência | in[B] = use[B] ∪ (out[B] − def[B]) |
| Junção | out[B] = ⋃ in[S], para S sucessor de B |

Iteração até nada mudar, visitando do último bloco para o primeiro (a informação anda para trás, então converge em menos voltas). **Termina** porque a transferência é monótona (mais vivas na saída nunca dá menos vivas na entrada) e os conjuntos só crescem, limitados pelo número de variáveis da unidade.

Dentro do bloco, a mesma regra vale instrução a instrução (`liveBefore`): antes de `x = a op b`, as vivas são {a, b} ∪ (vivas depois − {x}).

`cabal run Frevo -- --cfg arquivo.frevo` mostra in e out de cada bloco.

## 5. Propagação de constantes global (`Optimize.hs`)

A segunda análise. Sem ela, uma constante declarada antes de um laço (`Numero limite = 10`) não seria vista dentro dele, porque o laço começa num bloco novo.

É o algoritmo de Kildall:

| | |
|---|---|
| Direção | Para frente |
| Tipo | *Must* (todos os caminhos precisam concordar) |
| Reticulado, por variável | ⊤ (nenhum caminho analisado) acima de cada constante c, acima de ⊥ (não é constante) |
| Junção (∧) | c ∧ c = c; c ∧ c' = ⊥ se c ≠ c'; ⊤ ∧ v = v; ⊥ ∧ v = ⊥ |
| Valor inicial | entrada da unidade: tudo ⊥; os outros blocos: ⊤ |
| Transferência | simular o bloco: `x = c` dá x ↦ c; `x = a op b` com a e b constantes dá x ↦ a op b; qualquer outra escrita dá x ↦ ⊥ |

No código, o mapa de um bloco guarda só as variáveis constantes: variável fora do mapa está em ⊥, e bloco fora do mapa está em ⊤. A junção é a interseção dos mapas dos predecessores já analisados, ficando só as variáveis com o mesmo valor em todos. **Termina** porque cada variável só desce (⊤ → c → ⊥), no máximo duas vezes.

A transferência é a mesma função que reescreve o bloco (`foldBlock`), então a análise e a transformação não podem discordar.

## 6. Otimizações

`optimize` roda as três em sequência e repete até o código parar de mudar. Uma abre espaço para a outra: um `if` com condição constante vira `goto`, o bloco do outro lado fica inalcançável e sai, o label sem uso sai, dois blocos viram um e a propagação local enxerga mais.

### 6.1 Propagação de constantes e de cópias, com constant folding

Na entrada de cada bloco, o mapa vem da análise do §5. Dentro do bloco ele cresce instrução a instrução, e também guarda cópias (`y = x` dá y ↦ x). Cada instrução tem os operandos trocados pelo valor conhecido e é simplificada:

- `x = c₁ op c₂` → `x = c` (a conta é feita na compilação);
- `x = [c₁, …]`, `x = - c`, `x = nam c` → `x = c`;
- `x = call f(c₁, …)` com f da stdlib sem efeito (`encanga`, `quantoTem`, `pega`, `raiz`, …) → `x = c`;
- `if Certo goto L` → `goto L`; `if Errado goto L` → some; o mesmo para `ifFalse`;
- `x = x` → some.

Escrever x apaga o que se sabia de x e toda cópia que apontava para x.

**Preservação de comportamento.**
- A conta usa as mesmas funções do interpretador (`applyBinOp`, `callBuiltin`, de `Value.hs`), então dá o mesmo valor, inclusive com `Quebrado` (o valor guardado é o próprio `Double`, sem passar por texto) e com divisão e resto arredondando para baixo.
- **Constante é comparada pelo que imprime** (`sameValue`), não pelo `==` do `Double`: para ele `0.0 == -0.0`, e a junção do §5 juntaria um `x = 0.0` de um caminho com um `x = -0.0` de outro, imprimindo o sinal errado.
- **NaN não vira constante.** Como `NaN /= NaN`, o código com ele nunca pareceria igual ao da rodada anterior e a repetição do §6 não pararia (`1.0e308 * 10.0 - 1.0e308 * 10.0` travava o otimizador).
- **Se a conta falha, a instrução fica.** `1 / 0`, `pega([1, 2], 5)` e `raiz(-1.0)` continuam no código e falham na execução, na posição certa.
- A propagação de uma variável só acontece onde ela tem o mesmo valor em todo caminho que chega ali (§5). A de cópias é só local: dentro do bloco não há outro caminho que chegue no meio dele.
- Uma chamada não muda variável de quem chama: não existe global e a ruma é imutável. Por isso uma chamada só apaga o que se sabia do próprio destino.
- O folding de chamada nunca toca função do usuário: o usuário pode ter a própria `raiz`, sem `traz Matematica`.

### 6.2 Eliminação de código morto

Usa a vivacidade (§4). Cada bloco é percorrido de trás para frente a partir de out[B]; uma instrução que escreve x some se x não está viva depois dela e se ela não tem outro efeito.

**Preservação de comportamento.** Uma variável morta nunca mais é lida, então o valor dela não influencia nada. O cuidado é com o que a instrução faz além de escrever:
- **chamada nunca sai**: pode imprimir, ler a entrada, falhar ou não terminar;
- **divisão e resto só saem com divisor constante diferente de zero**: `d = 1 / z` morto ainda pode ser a divisão por zero que encerra o programa;
- saltos, `return` e marcas não escrevem variável e nunca saem, então um laço infinito continua infinito.

### 6.3 Código inalcançável e limpeza de saltos

Tira os blocos que nenhum caminho do CFG alcança a partir da entrada (busca em largura), o `goto L` logo antes de `L:`, os labels que nenhum salto usa e as marcas que ficaram sem comando depois delas.

**Preservação de comportamento.** Bloco inalcançável nunca executa. O bloco que vem depois de um bloco alcançável sem salto também é alcançável, então tirar blocos não muda para onde cada fim de bloco cai. Label só serve de destino de salto. Uma marca seguida de outra (só com labels no meio) é sobrescrita antes de qualquer instrução rodar.

## 7. Evidência: antes e depois

Saída de `cabal run Frevo -- --stats` (a entrada de `03_feira` é `Painho`). "No código" conta as instruções de todas as unidades; "executadas" conta as instruções que o interpretador de TAC executou numa execução completa. `Label` e `Mark` não contam.

| Programa | No código (antes → depois) | Executadas (antes → depois) |
|---|---|---|
| `01_bom_dia` | 1 → 1 | 1 → 1 |
| `02_passos` | 26 → 24 | 79 → 72 |
| `03_feira` | 25 → 23 | 38 → 36 |
| `04_oficina` | 73 → 53 | 144 → 124 |
| `05_bloco` | 17 → 9 | 39 → 26 |

O `05_bloco` foi escrito para mostrar as três otimizações juntas: `alas * foliõesPorAla` vira `1000`; dentro do laço, `ala < alas` vira `ala < 4` e `foliõesPorAla * 2` vira `500` (propagação global); o `se depurando` some (condição constante e bloco inalcançável); `rascunho` some (código morto).

O ganho nos exemplos 02 e 03 é pequeno porque o trabalho deles está em laços cujas variáveis mudam a cada volta, e as otimizações escolhidas não mexem em laço (ver §9).

## 8. Como se sabe que está certo

- `test/Frevo/OptimizeSpec.hs` roda cada exemplo e 21 programas de regressão no **interpretador da AST**, no **TAC sem otimizar** e no **TAC otimizado**, e exige a mesma saída e o mesmo erro, com a mesma posição. Os casos incluem os que quebrariam uma otimização descuidada: `x = y e x`, `pracada` que reatribui a própria ruma, cópia que perde a origem, `1 / 0` constante, chamada morta que falha, erro dentro de função chamada na condição de um laço.
- `LowerSpec` confere o TAC de cada construção instrução a instrução; `CFGSpec` confere blocos, sucessores, in e out da vivacidade; `OptimizeSpec` confere cada otimização isolada, que a otimização nunca aumenta o código e que otimizar de novo não muda nada.
- Cada parte foi quebrada de propósito, uma de cada vez, e a suíte rodada de novo:

| Quebra | Resultado |
|---|---|
| Código morto apaga divisão por variável | 1 teste falha |
| Não invalidar a cópia quando a origem muda | 1 teste falha (`cópia cuja origem muda depois`, que entrou por causa desta quebra: antes dele, nenhum falhava) |
| Junção da análise global pega só o primeiro predecessor | a suíte não termina: a análise deixa de ser monótona e não estabiliza |
| `e` escreve direto no destino | 1 teste falha |
| Sem a marca na condição do `enquanto` | 1 teste falha |
| O interpretador de TAC não restaura a posição depois da chamada | 1 teste falha |
| Folding do `ifFalse` invertido | 8 testes falham |
| CFG sem o sucessor de *fallthrough* do `ifFalse` | a suíte não termina: o laço vira infinito |

## 9. Limites conhecidos

- **Sem otimização de laço.** Não há movimentação de código invariante, redução de força nem eliminação de variável de indução; por isso o número de instruções executadas cai pouco em laço com variável que muda.
- **Propagação de constantes sem caminho condicional.** Ela não descarta o lado de um `se` que nunca roda antes de juntar os valores (seria a SCCP, de Wegman e Zadeck). O `se` com condição constante sai pela limpeza (§6.3) e o efeito aparece na rodada seguinte.
- **O Python sai da AST tipada, não do TAC otimizado.** O TAC não guarda o tipo de cada operação, e a divisão do Python depende dele (`//` para `Numero`, `/` para `Quebrado`). O TAC otimizado é executado pelo interpretador de TAC, que é onde as medidas do §7 são feitas.
