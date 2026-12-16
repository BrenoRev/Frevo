# Frevo — decisões das quatro entregas

Documento final do projeto. Reúne, por entrega, cada decisão de projeto, a alternativa descartada e o motivo. O detalhe formal de cada parte está no documento indicado na seção.

| Entrega | Produto | Documento detalhado |
|---|---|---|
| 1 | Definição da linguagem | [especificacao.md](especificacao.md) |
| 2 | Gramática e parser | [gramatica.ebnf](gramatica.ebnf) |
| 3 | Sistema de tipos e interpretador | [tipos.md](tipos.md), [semantica.md](semantica.md) |
| 4 | Geração de código e otimização | [tac.md](tac.md) |

O caminho de um programa pelo compilador:

```
arquivo .frevo ─▶ parser ─▶ Loader (traz "arquivo") ─▶ type checker ─▶ AST tipada
                                                                        │
                       ┌───────────────────────┬────────────────────────┤
                       ▼                       ▼                        ▼
                 interpretador           gerador Python            TAC ─▶ CFG ─▶ análises ─▶ TAC otimizado
                 (big-step)              + runtime                                              │
                                                                         interpretador de TAC ◀─┘
```

## Entrega 1 — Definição da linguagem

| Decisão | Escolha | Alternativa descartada e por quê |
|---|---|---|
| Propósito | Geral, voltada ao ensino, com vocabulário pernambucano | Linguagem de domínio específico: o público motiva o vocabulário, não restringe o que dá para escrever |
| Paradigma | Imperativo | Funcional: o "faça isto, depois aquilo" é o que se ensina primeiro |
| Tipagem | Estática, com anotação obrigatória | Dinâmica: o erro só apareceria rodando; inferência: custo sem ganho para quem aprende |
| Sintaxe | Superfície de Python, blocos fechados por `cabousse` | Indentação significativa: tiraria a gramática do livre de contexto |
| Tipos | `Numero`, `Quebrado`, `Prosa`, `Certeza`, `Ruma de T`, `Nadica` | Tipos compostos e polimorfismo: fora da primeira versão, como pede o enunciado |
| Núcleo × stdlib | Só tem sintaxe o que muda o fluxo ou precisa de forma própria; o resto é função (`espia`, `bota`, `Matematica`, `Texto`) | Mais palavras reservadas: aumentariam a gramática sem ensinar nada novo |
| Cortes | Sem `!=`, indexação `xs[i]`, senão-se, lambdas | Cada um tem equivalente com o que já existe (`nam (a == b)`, `pega`, `se` aninhado, `aplica` com nome de função) |

## Entrega 2 — Gramática e parser

| Decisão | Escolha | Alternativa descartada e por quê |
|---|---|---|
| Estratégia | Parser combinators (Megaparsec), descida recursiva | Gerador (Happy/Alex): mais uma linguagem para aprender e mensagens de erro piores |
| Classe da gramática | LL(1) no nível de tokens | LR: desnecessário depois de fatorar a gramática |
| Léxico | Integrado ao parser (scannerless), com `rword` e `pIdentifier` separando palavra reservada de nome | Lexer separado: exigiria token com posição e instância de `Stream` |
| Precedência | Tabela declarativa (`makeExprParser`), documentada no cabeçalho da gramática | Uma função por nível: mesmo resultado, mais código |
| *Dangling else* | Eliminado: todo bloco fecha com `cabousse` | "else mais próximo": deixa a ambiguidade na gramática |
| AST | Tipo de dados próprio (`AST.hs`), com a posição de cada comando em `SAt` | Posição em cada expressão: mexeria em todos os construtores |
| Erros | Mensagem do Megaparsec com arquivo, linha e coluna | Camada própria de mensagens: código sem exigência do enunciado |

## Entrega 3 — Sistema de tipos e interpretador

| Decisão | Escolha | Alternativa descartada e por quê |
|---|---|---|
| Checagem | Dirigida pela sintaxe, de baixo para cima, numa passada | Hindley-Milner: teoria e código demais para uma linguagem sem polimorfismo |
| Lista vazia | Modo de verificação `Γ ⊢ e ⇐ τ` só para ela | Tipo "lista de qualquer coisa": exigiria subtipagem ou unificação |
| Ambiente Γ | `ReaderT Env (Except TypeError)`; `local` dá o escopo léxico | Estado mutável: teria de desfazer cada declaração na saída do bloco |
| Funções | Corpo enxerga só os parâmetros; vale da definição em diante | Enxergar as globais: aceitaria programa que trava |
| Retorno em todo caminho | Análise conservadora (laço não conta) | Exata: exigiria decidir se o laço termina |
| Saída da checagem | AST tipada (`TypedAST.hs`) | Descartar os tipos: o gerador e o TAC teriam de inferi-los de novo |
| Semântica | Big-step, com resultado `normal / poparrar / segue / devolve v` | Small-step: contextos ou continuações; exceção do Haskell: esconde o fluxo |
| Execução | Pilha de escopos em `StateT`, separada de Γ | Um mapa só: a declaração do bloco não sumiria no `cabousse` |
| `Numero` | Inteiro sem limite (`Integer`) | 64 bits: a conta daria a volta sem aviso |
| Divisão por zero | Erro de execução em `Numero` e `Quebrado` | `Infinity`: ensina menos que a mensagem |
| `e` / `ou` | Curto-circuito | Avaliar os dois lados: `x == 0 ou 10 / x > 1` quebraria |
| Importação | `Loader.hs` resolve `traz "arquivo"` antes do type checker, com detecção de ciclo | I/O no type checker e no interpretador: misturaria fases puras com arquivo |
| Alta ordem | `aplica`/`enxuga` recebem o nome de uma função | Lambdas: exigiriam tipo função, closures e *closure conversion* |

## Entrega 4 — Geração de código e otimização

### Geração de Python

| Decisão | Escolha | Alternativa descartada e por quê |
|---|---|---|
| Linguagem alvo | Python | Tem inteiro sem limite, divisão e resto para baixo e curto-circuito; quase tudo traduz direto |
| Entrada do gerador | AST tipada | AST sem tipos: `/` entre `Numero` e entre `Quebrado` viram operações diferentes |
| Diferenças do Python | Concentradas num runtime (`runtime/frevo_runtime.py`): impressão de `Certo`, índice negativo, mensagens em português | Espalhar no código gerado: cada diferença repetida em todo programa |
| Escopo | Alfa-renomeação (`_v_total_1`), porque o Python não tem escopo de bloco | Nomes originais: o sombreamento sobrescreveria a variável de fora |
| Nomes | Prefixos `_v_` e `_fn_`; acento vira código hexadecimal | Nome cru: colidiria com palavra reservada do Python e com a normalização NFKC |
| Posição dos erros | `_frevo_set_pos` antes de cada comando e antes de cada teste do `enquanto` (que vira `while True` com `break`), restaurada no fim de cada função | Sem posição: o erro do Python não diria a linha da Frevo; `while c:` simples: o erro na condição apontaria o último comando do corpo |
| Equivalência | `scripts/test_codegen.py` compara saída, erro e código de saída do interpretador e do Python | Só olhar o código gerado: não prova nada sobre o comportamento |

### TAC, análise e otimização

| Decisão | Escolha | Alternativa descartada e por quê |
|---|---|---|
| Representação intermediária | TAC com operandos nomeados, `call` n-ário | Quádruplas com `param` separado: mesmo poder, código mais longo de ler |
| Entrada | AST tipada | AST sem tipos: `aplica`, `enxuga` e `pracada` precisariam redescobrir a forma da ruma |
| `e` / `ou` | Saltos condicionais | Instrução booleana: avaliaria os dois lados e quebraria o curto-circuito |
| Escopo | Alfa-renomeação (`x.3`); temporários, labels e variáveis do mesmo contador | Escopo no TAC: complicaria toda análise |
| Funções | Uma unidade por função, sem variável livre | Unidade única: a análise misturaria variáveis de funções diferentes |
| Alta ordem | `aplica`/`enxuga` viram laço com chamada direta | Valor-função no TAC: exigiria chamada indireta |
| Posição | Pseudo-instrução `Mark`, que não conta nem executa | Posição em toda instrução: cada otimização teria de carregá-la |
| Análises | Vivacidade (para trás, *may*) e propagação de constantes de Kildall (para frente, *must*) | *Reaching definitions*: daria a propagação também, com mais trabalho e conjuntos maiores |
| Otimizações | Propagação de constantes e cópias com folding; código morto; código inalcançável | Otimização de laço: maior ganho em execução, mais difícil de argumentar que preserva o comportamento |
| Folding | Usa as mesmas funções do interpretador; conta que falha fica para a execução | Reimplementar as contas: duas versões que podem discordar |
| Validação | Interpretador de TAC que conta as instruções executadas; testes comparam interpretador da AST, TAC e TAC otimizado | Medir tempo: ruído maior que o ganho em programas pequenos |

Números antes e depois em [tac.md §7](tac.md#7-evidência-antes-e-depois).

## O que ficou para depois

- Gerar Python a partir do TAC otimizado. O TAC precisaria guardar o tipo de cada operação, por causa da divisão.
- Otimizações de laço (código invariante, redução de força) e propagação de constantes condicional (SCCP).
- Recursão muito funda no Python gerado vira o erro "limite de recursão excedido"; o interpretador da Frevo não tem esse limite.
