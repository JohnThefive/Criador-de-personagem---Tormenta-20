/// Definição de uma condição oficial de Tormenta 20 (Edição Jogo do Ano)
/// compartilhada entre o Escudo do Mestre, os Blocos de Perigo no mapa e os tokens.
class CondicaoEscudoT20 {
  final String nome;
  final String categoria;
  final String descricao;

  const CondicaoEscudoT20(this.nome, this.categoria, this.descricao);
}

class CatalogoCondicoesEscudoT20 {
  CatalogoCondicoesEscudoT20._();

  static const List<CondicaoEscudoT20> todas = [
    CondicaoEscudoT20(
      'Abalado',
      'Mental',
      '-2 em testes de perícia. Se ficar abalado novamente, fica Amedrontado.',
    ),
    CondicaoEscudoT20(
      'Agarrado',
      'Física',
      'Desprevenido e imóvel. -2 nos testes de ataque e só pode usar armas leves.',
    ),
    CondicaoEscudoT20(
      'Alquebrado',
      'Mental',
      'O custo em PM de todas as suas habilidades e magias aumenta em +1.',
    ),
    CondicaoEscudoT20(
      'Amedrontado',
      'Mental',
      '-5 em testes de perícia e não pode se aproximar voluntariamente da fonte do medo.',
    ),
    CondicaoEscudoT20(
      'Atordoado',
      'Mental',
      'Fica desprevenido e não pode realizar nenhuma ação no seu turno.',
    ),
    CondicaoEscudoT20(
      'Caído',
      'Física',
      '-5 no ataque corpo a corpo, 1,5m deslocamento; Defesa -5 vs corpo a corpo e +5 vs distância.',
    ),
    CondicaoEscudoT20(
      'Cego',
      'Sentidos',
      'Desprevenido, -5 em perícias baseadas em Força/Destreza, 50% de falha em ataques.',
    ),
    CondicaoEscudoT20(
      'Confuso',
      'Mental',
      'Comportamento aleatório no início do turno (1d6: ataca aliado, fica parado, etc.).',
    ),
    CondicaoEscudoT20(
      'Debilitado',
      'Física',
      '-5 em testes de atributos físicos (Força, Destreza, Constituição) e perícias associadas.',
    ),
    CondicaoEscudoT20(
      'Desprevenido',
      'Física',
      '-5 na Defesa e em Reflexos.',
    ),
    CondicaoEscudoT20(
      'Enfeitiçado',
      'Mental',
      'Trata o conjurador como um amigo próximo e não realiza ações hostis contra ele.',
    ),
    CondicaoEscudoT20(
      'Enredado',
      'Física',
      'Deslocamento reduzido à metade, não pode correr nem fazer investida, -2 no ataque.',
    ),
    CondicaoEscudoT20(
      'Esmagado',
      'Física',
      'Sofre dano contínuo de impacto e fica indefeso até escapar.',
    ),
    CondicaoEscudoT20(
      'Esmorecido',
      'Mental',
      '-5 em testes de atributos mentais (Inteligência, Sabedoria, Carisma).',
    ),
    CondicaoEscudoT20(
      'Exausto',
      'Física',
      'Debilitado, lento e vulnerável. Descanso de 1 hora reduz para Fatigado.',
    ),
    CondicaoEscudoT20(
      'Fascinado',
      'Mental',
      '-5 na Percepção e não pode realizar ações além de observar o efeito fascinante.',
    ),
    CondicaoEscudoT20(
      'Fatigado',
      'Física',
      '-2 em testes de perícia. Não pode correr nem fazer investida. Se fatigar novamente, fica Exausto.',
    ),
    CondicaoEscudoT20(
      'Frágil',
      'Física',
      'Redução de Dano (RD) reduzida pela metade e sofre +50% de dano de ataques físicos.',
    ),
    CondicaoEscudoT20(
      'Furtivo',
      'Sentidos',
      'Inimigos não sabem sua localização exata até realizarem teste de Percepção contra sua Furtividade.',
    ),
    CondicaoEscudoT20(
      'Imobilizado',
      'Física',
      'Desprevenido, não pode se mover nem falar. Apenas ações mentais são permitidas.',
    ),
    CondicaoEscudoT20(
      'Inconsciente',
      'Sentidos',
      'Indefeso, desmaia e não pode realizar ações. Ocorre com 0 ou menos PV.',
    ),
    CondicaoEscudoT20(
      'Indefeso',
      'Física',
      'Desprevenido, sofre -10 na Defesa e falha automaticamente em testes de Reflexos.',
    ),
    CondicaoEscudoT20(
      'Lento',
      'Física',
      'Todas as formas de deslocamento são reduzidas à metade e não pode correr.',
    ),
    CondicaoEscudoT20(
      'Ofuscado',
      'Sentidos',
      '-2 em testes de ataque e em testes de Percepção baseados em visão.',
    ),
    CondicaoEscudoT20(
      'Paralisado',
      'Física',
      'Fica imóvel e indefeso. Apenas ações puramente mentais são possíveis.',
    ),
    CondicaoEscudoT20(
      'Pasmo',
      'Mental',
      'Não pode realizar nenhuma ação durante a rodada (mantém suas defesas normais).',
    ),
    CondicaoEscudoT20(
      'Petrificado',
      'Física',
      'Transformado em estátua de pedra: inconsciente e com RD 10 contra todos os danos.',
    ),
    CondicaoEscudoT20(
      'Sangrando',
      'Física',
      'No início de cada turno, faz teste de Constituição (CD 15) ou perde 1d6 PV.',
    ),
    CondicaoEscudoT20(
      'Surpreendido',
      'Sentidos',
      'Fica desprevenido e não pode agir na primeira rodada do combate.',
    ),
    CondicaoEscudoT20(
      'Surdo',
      'Sentidos',
      '-5 em Percepção para ouvir, iniciativa -2 e falha automática para ouvir sons.',
    ),
    CondicaoEscudoT20(
      'Vulnerável',
      'Física',
      'Sofre -2 na Defesa e não pode aplicar bônus de escudo ou esquiva.',
    ),
  ];

  static CondicaoEscudoT20? porNome(String nome) {
    final alvo = nome.trim().toLowerCase();
    for (final c in todas) {
      if (c.nome.toLowerCase() == alvo) return c;
    }
    return null;
  }
}
