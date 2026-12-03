# Análise de integridade com HMAC-SHA256

## Objetivo

Verificar se uma alteração em uma mensagem é detectada e comparar um hash sem
chave (SHA-256) com um código de autenticação com chave (HMAC-SHA256).

## Implementação

- `scripts/hmac_demo.py`: gera (`generate`) e verifica (`verify`) a tag
  HMAC-SHA256 de uma mensagem. A comparação usa `hmac.compare_digest`.
- `auth/hmac.env`: chave fictícia do laboratório, lida pela variável de ambiente
  `LAB_HMAC_KEY`. O script nunca imprime a chave.
- `scripts/test_hmac.sh`: executa os cenários e grava as evidências.

Para reproduzir, na raiz do repositório:

```sh
./scripts/test_hmac.sh
```

## Resultados

A mensagem original é `transfer=100;to=bob`. A alterada,
`transfer=900;to=bob`, difere em um único caractere.

| Cenário | Verificação | Evidência |
| --- | --- | --- |
| 1. Mensagem íntegra com a tag original | Aceita | `hmac_antes.txt` |
| 2. Mensagem alterada com a tag original | Rejeitada | `hmac_depois.txt` |
| 3a. Mensagem alterada com SHA-256 recalculado | Aceita | `hmac_depois.txt` |
| 3b. Mensagem alterada com HMAC feito com outra chave | Rejeitada | `hmac_depois.txt` |

No cenário 2, o receptor recalcula o HMAC sobre a mensagem recebida. Como o
conteúdo mudou, o valor calculado não coincide com a tag enviada.

## Hash simples × HMAC

O SHA-256 não usa segredo: qualquer pessoa calcula o hash de qualquer mensagem.
Ele permite detectar corrupção acidental, ou alterações quando o hash de
referência chega por um canal confiável. Se mensagem e hash trafegam juntos, um
atacante altera a mensagem, recalcula o hash e substitui os dois. O receptor não
percebe a falsificação (cenário 3a).

O HMAC combina a mensagem com uma chave secreta conhecida apenas pelo emissor e
pelo receptor. Sem a chave, o atacante pode alterar a mensagem, mas não consegue
produzir uma tag válida para ela (cenário 3b). Assim, o HMAC verifica a
integridade e também a autenticidade da origem, entre quem compartilha a chave.

## Comparação em tempo constante

Uma comparação comum de textos pode terminar no primeiro caractere diferente, e
o tempo de resposta pode revelar quantos caracteres iniciais de uma tag forjada
estão corretos. `hmac.compare_digest` evita que o tempo dependa do conteúdo
comparado, reduzindo o risco desse ataque de temporização. Os testes deste
laboratório não medem tempos.

## Limitações

- **Distribuição da chave:** emissor e receptor precisam receber a mesma chave
  por um canal seguro antes de se comunicar. O laboratório não resolve esse
  problema: a chave é fictícia e está em um arquivo versionado. Em produção, ela
  não deve ficar no repositório, e é preciso controlar acesso, armazenamento
  (por exemplo, em um cofre de segredos), rotação e revogação. A troca pode usar
  um protocolo de estabelecimento de chaves autenticado, como o do TLS.
- **Sem confidencialidade:** o HMAC não cifra. A mensagem continua legível para
  quem observa o canal.
- **Sem não repúdio:** como os dois lados têm a mesma chave, qualquer um deles
  pode gerar a tag. Não é possível provar a um terceiro quem criou a mensagem;
  para isso são usadas assinaturas digitais.
- **Sem proteção contra repetição:** uma mensagem antiga reenviada com sua tag
  continua válida. É preciso incluir no conteúdo autenticado um número de
  sequência, *nonce* ou *timestamp*, e o receptor deve conferi-lo.
- **Dependência do segredo:** se a chave vazar, ou for fraca o bastante para ser
  adivinhada, o atacante consegue forjar tags válidas.

## Conclusão

A alteração de um único caractere foi detectada pelo HMAC-SHA256. O hash sem
chave aceitou a mensagem falsificada quando o atacante também o substituiu. O
HMAC protege a integridade enquanto a chave permanecer secreta, e deve ser
combinado com outros mecanismos quando houver necessidade de sigilo, não repúdio
ou proteção contra repetição.