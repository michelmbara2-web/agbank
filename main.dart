import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final armazenamento = await AppStorage.carregar();

  runApp(
    TchupatinhaApp(
      armazenamento: armazenamento,
    ),
  );
}

// ============================================================
// TIPOS
// ============================================================

enum TipoEmprestimo {
  semanal,
  mensal,
}

// ============================================================
// CLIENTE
// ============================================================

class Cliente {
  String id;
  String nome;
  String telefone;
  double valorEmprestado;
  double juros;
  TipoEmprestimo tipo;

  // 1 = segunda
  // 2 = terça
  // ...
  // 7 = domingo
  int diaSemana;

  // 1 até 31
  int diaMes;

  Cliente({
    required this.id,
    required this.nome,
    required this.telefone,
    required this.valorEmprestado,
    required this.juros,
    required this.tipo,
    required this.diaSemana,
    required this.diaMes,
  });

  // Valor dos juros do período.
  double get valorJuros {
    return valorEmprestado * juros / 100;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nome': nome,
      'telefone': telefone,
      'valorEmprestado': valorEmprestado,
      'juros': juros,
      'tipo': tipo.name,
      'diaSemana': diaSemana,
      'diaMes': diaMes,
    };
  }

  factory Cliente.fromMap(Map<String, dynamic> map) {
    return Cliente(
      id: map['id'] ?? '',
      nome: map['nome'] ?? '',
      telefone: map['telefone'] ?? '',
      valorEmprestado:
          (map['valorEmprestado'] as num?)?.toDouble() ?? 0,
      juros:
          (map['juros'] as num?)?.toDouble() ?? 0,
      tipo: map['tipo'] == 'mensal'
          ? TipoEmprestimo.mensal
          : TipoEmprestimo.semanal,
      diaSemana: map['diaSemana'] ?? 1,
      diaMes: map['diaMes'] ?? 1,
    );
  }
}

// ============================================================
// ARMAZENAMENTO PERMANENTE
// ============================================================

class AppStorage extends ChangeNotifier {
  static const String chaveClientes = 'tchupatinha_clientes';
  static const String chavePagamentos = 'tchupatinha_pagamentos';

  final SharedPreferences prefs;

  final List<Cliente> clientes;

  // Guarda:
  // clienteId + período
  //
  // Exemplo semanal:
  // 123|W-2026-8-10
  //
  // Exemplo mensal:
  // 123|M-2026-8
  final Set<String> pagamentos;

  AppStorage({
    required this.prefs,
    required this.clientes,
    required this.pagamentos,
  });

  static Future<AppStorage> carregar() async {
    final prefs =
        await SharedPreferences.getInstance();

    final lista = <Cliente>[];

    final clientesSalvos =
        prefs.getString(chaveClientes);

    if (clientesSalvos != null) {
      try {
        final dados =
            jsonDecode(clientesSalvos);

        for (final item in dados) {
          lista.add(
            Cliente.fromMap(
              Map<String, dynamic>.from(item),
            ),
          );
        }
      } catch (_) {}
    }

    final pagamentosSalvos =
        prefs.getStringList(chavePagamentos) ??
            [];

    return AppStorage(
      prefs: prefs,
      clientes: lista,
      pagamentos: pagamentosSalvos.toSet(),
    );
  }

  Future<void> salvar() async {
    await prefs.setString(
      chaveClientes,
      jsonEncode(
        clientes
            .map((cliente) => cliente.toMap())
            .toList(),
      ),
    );

    await prefs.setStringList(
      chavePagamentos,
      pagamentos.toList(),
    );

    notifyListeners();
  }

  // ==========================================================
  // PERÍODO ATUAL
  // ==========================================================

  String periodoAtual(
    Cliente cliente,
    DateTime data,
  ) {
    if (cliente.tipo ==
        TipoEmprestimo.semanal) {
      final inicioSemana =
          data.subtract(
        Duration(
          days: data.weekday - 1,
        ),
      );

      return 'W-${inicioSemana.year}-'
          '${inicioSemana.month}-'
          '${inicioSemana.day}';
    }

    return 'M-${data.year}-${data.month}';
  }

  String chavePagamento(
    Cliente cliente,
    DateTime data,
  ) {
    return '${cliente.id}|'
        '${periodoAtual(cliente, data)}';
  }

  bool estaPago(
    Cliente cliente,
    DateTime data,
  ) {
    return pagamentos.contains(
      chavePagamento(cliente, data),
    );
  }

  Future<void> alternarPagamento(
    Cliente cliente,
    DateTime data,
  ) async {
    final chave =
        chavePagamento(cliente, data);

    if (pagamentos.contains(chave)) {
      pagamentos.remove(chave);
    } else {
      pagamentos.add(chave);
    }

    await salvar();
  }

  // ==========================================================
  // CLIENTES
  // ==========================================================

  Future<void> adicionarCliente(
    Cliente cliente,
  ) async {
    clientes.add(cliente);
    await salvar();
  }

  Future<void> editarCliente(
    Cliente cliente,
  ) async {
    final indice =
        clientes.indexWhere(
      (item) => item.id == cliente.id,
    );

    if (indice >= 0) {
      clientes[indice] = cliente;
    }

    await salvar();
  }

  Future<void> excluirCliente(
    Cliente cliente,
  ) async {
    clientes.removeWhere(
      (item) => item.id == cliente.id,
    );

    pagamentos.removeWhere(
      (item) =>
          item.startsWith('${cliente.id}|'),
    );

    await salvar();
  }
}

// ============================================================
// APLICATIVO
// ============================================================

class TchupatinhaApp extends StatelessWidget {
  final AppStorage armazenamento;

  const TchupatinhaApp({
    super.key,
    required this.armazenamento,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return AnimatedBuilder(
      animation: armazenamento,
      builder: (
        context,
        child,
      ) {
        return MaterialApp(
          debugShowCheckedModeBanner:
              false,
          title: 'Tchupatinha',
          theme: ThemeData(
            useMaterial3: true,
            colorScheme:
                ColorScheme.fromSeed(
              seedColor:
                  const Color(
                0xff3157D5,
              ),
            ),
            scaffoldBackgroundColor:
                const Color(
              0xffF5F7FB,
            ),
          ),
          home: TelaPrincipal(
            armazenamento:
                armazenamento,
          ),
        );
      },
    );
  }
}

// ============================================================
// TELA PRINCIPAL
// ============================================================

class TelaPrincipal
    extends StatefulWidget {
  final AppStorage armazenamento;

  const TelaPrincipal({
    super.key,
    required this.armazenamento,
  });

  @override
  State<TelaPrincipal> createState() =>
      _TelaPrincipalState();
}

class _TelaPrincipalState
    extends State<TelaPrincipal> {
  late DateTime hoje;

  late int diaSemanaSelecionado;
  late int diaMesSelecionado;

  @override
  void initState() {
    super.initState();

    hoje = DateTime.now();

    diaSemanaSelecionado =
        hoje.weekday;

    diaMesSelecionado =
        hoje.day;
  }

  // ==========================================================
  // ÚLTIMO DIA DO MÊS
  // ==========================================================

  int ultimoDiaDoMes(
    int ano,
    int mes,
  ) {
    return DateTime(
      ano,
      mes + 1,
      0,
    ).day;
  }

  // ==========================================================
  // REGRA DO DIA 31
  // ==========================================================

  int diaMensalReal(
    Cliente cliente,
  ) {
    final ultimo =
        ultimoDiaDoMes(
      hoje.year,
      hoje.month,
    );

    if (cliente.diaMes >
        ultimo) {
      return ultimo;
    }

    return cliente.diaMes;
  }

  // ==========================================================
  // CLIENTES DO DIA
  // ==========================================================

  List<Cliente>
      get clientesDoDia {
    return widget
        .armazenamento
        .clientes
        .where(
      (cliente) {
        if (cliente.tipo ==
            TipoEmprestimo
                .semanal) {
          return cliente
                  .diaSemana ==
              diaSemanaSelecionado;
        }

        return diaMensalReal(
                cliente) ==
            diaMesSelecionado;
      },
    ).toList();
  }

  // ==========================================================
  // DINHEIRO
  // ==========================================================

  String dinheiro(
    double valor,
  ) {
    return 'R\$ '
        '${valor.toStringAsFixed(2).replaceAll('.', ',')}';
  }

  // ==========================================================
  // TOTAL DE JUROS DO DIA
  // ==========================================================

  double get totalJuros {
    double total = 0;

    for (final cliente
        in clientesDoDia) {
      if (!widget.armazenamento
          .estaPago(
        cliente,
        hoje,
      )) {
        total +=
            cliente.valorJuros;
      }
    }

    return total;
  }

  // ==========================================================
  // DIAS DA SEMANA
  // ==========================================================

  String nomeDia(
    int dia,
  ) {
    const nomes = [
      'SEG',
      'TER',
      'QUA',
      'QUI',
      'SEX',
      'SÁB',
      'DOM',
    ];

    return nomes[dia - 1];
  }

  // ==========================================================
  // WHATSAPP
  // ==========================================================

  Future<void> abrirWhatsApp(
    String telefone,
  ) async {
    String numero =
        telefone.replaceAll(
      RegExp(
        r'[^0-9]',
      ),
      '',
    );

    if (numero.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(
        const SnackBar(
          content: Text(
            'Telefone não cadastrado.',
          ),
        ),
      );

      return;
    }

    // Caso tenha colocado somente
    // o número brasileiro sem o 55.
    if (!numero.startsWith('55')) {
      numero = '55$numero';
    }

    final uri = Uri.parse(
      'https://wa.me/$numero',
    );

    try {
      final abriu =
          await launchUrl(
        uri,
        mode: LaunchMode
            .externalApplication,
      );

      if (!abriu &&
          mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível abrir o WhatsApp.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(
          const SnackBar(
            content: Text(
              'Erro ao abrir o WhatsApp.',
            ),
          ),
        );
      }
    }
  }

  // ==========================================================
  // CADASTRO
  // ==========================================================

  Future<void> abrirCadastro({
    Cliente? cliente,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            TelaCadastro(
          armazenamento:
              widget.armazenamento,
          cliente:
              cliente,
        ),
      ),
    );
  }

  // ==========================================================
  // BUILD
  // ==========================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Tchupatinha',
          style: TextStyle(
            fontWeight:
                FontWeight.w900,
          ),
        ),
        actions: [
          IconButton(
            onPressed: () =>
                abrirCadastro(),
            icon: const Icon(
              Icons
                  .person_add_alt_1,
            ),
          ),
        ],
      ),

      floatingActionButton:
          FloatingActionButton.extended(
        onPressed: () =>
            abrirCadastro(),
        icon: const Icon(
          Icons.add,
        ),
        label: const Text(
          'Novo empréstimo',
        ),
      ),

      body: SafeArea(
        child: ListView(
          padding:
              const EdgeInsets.fromLTRB(
            12,
            5,
            12,
            100,
          ),
          children: [

            // ==================================================
            // CABEÇALHO
            // ==================================================

            Container(
              padding:
                  const EdgeInsets.all(
                20,
              ),
              decoration:
                  BoxDecoration(
                gradient:
                    const LinearGradient(
                  colors: [
                    Color(
                      0xff3157D5,
                    ),
                    Color(
                      0xff6849D8,
                    ),
                  ],
                ),
                borderRadius:
                    BorderRadius
                        .circular(
                  24,
                ),
              ),
              child: const Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor:
                        Colors.white24,
                    child:
                        Icon(
                      Icons
                          .account_balance_wallet_rounded,
                      color:
                          Colors.white,
                      size: 32,
                    ),
                  ),
                  SizedBox(
                    width: 14,
                  ),
                  Column(
                    crossAxisAlignment:
                        CrossAxisAlignment
                            .start,
                    children: [
                      Text(
                        'Tchupatinha',
                        style:
                            TextStyle(
                          color:
                              Colors.white,
                          fontSize:
                              25,
                          fontWeight:
                              FontWeight
                                  .w900,
                        ),
                      ),
                      Text(
                        'Controle de empréstimos',
                        style:
                            TextStyle(
                          color:
                              Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(
              height: 18,
            ),

            // ==================================================
            // SEMANAL
            // ==================================================

            const Text(
              'COBRANÇA SEMANAL',
              style:
                  TextStyle(
                fontWeight:
                    FontWeight.w900,
                fontSize:
                    16,
              ),
            ),

            const SizedBox(
              height: 9,
            ),

            SizedBox(
              height: 68,
              child:
                  ListView.separated(
                scrollDirection:
                    Axis.horizontal,
                itemCount:
                    7,
                separatorBuilder:
                    (_, __) =>
                        const SizedBox(
                  width: 7,
                ),
                itemBuilder:
                    (
                  context,
                  index,
                ) {
                  final dia =
                      index + 1;

                  final selecionado =
                      dia ==
                          diaSemanaSelecionado;

                  final hojeMesmo =
                      dia ==
                          DateTime
                              .now()
                              .weekday;

                  return SizedBox(
                    width: 72,
                    child:
                        FilledButton(
                      onPressed:
                          () {
                        setState(
                          () {
                            diaSemanaSelecionado =
                                dia;
                          },
                        );
                      },
                      style:
                          FilledButton
                              .styleFrom(
                        backgroundColor:
                            selecionado
                                ? const Color(
                                    0xff3157D5,
                                  )
                                : Colors
                                    .white,
                        foregroundColor:
                            selecionado
                                ? Colors
                                    .white
                                : const Color(
                                    0xff28334D,
                                  ),
                        shape:
                            RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius
                                  .circular(
                            15,
                          ),
                        ),
                      ),
                      child:
                          Column(
                        mainAxisAlignment:
                            MainAxisAlignment
                                .center,
                        children: [
                          Text(
                            nomeDia(
                              dia,
                            ),
                            style:
                                const TextStyle(
                              fontWeight:
                                  FontWeight
                                      .w900,
                            ),
                          ),
                          if (hojeMesmo)
                            const Text(
                              'HOJE',
                              style:
                                  TextStyle(
                                fontSize:
                                    9,
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(
              height: 18,
            ),

            // ==================================================
            // CALENDÁRIO
            // ==================================================

            const Text(
              'DIA DO MÊS',
              style:
                  TextStyle(
                fontWeight:
                    FontWeight.w900,
                fontSize:
                    16,
              ),
            ),

            const SizedBox(
              height: 9,
            ),

            Container(
              padding:
                  const EdgeInsets.all(
                10,
              ),
              decoration:
                  BoxDecoration(
                color:
                    const Color(
                  0xffE8F7EE,
                ),
                borderRadius:
                    BorderRadius
                        .circular(
                  20,
                ),
              ),
              child:
                  GridView.builder(
                shrinkWrap:
                    true,
                physics:
                    const NeverScrollableScrollPhysics(),
                itemCount:
                    31,
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount:
                      7,
                  crossAxisSpacing:
                      7,
                  mainAxisSpacing:
                      7,
                ),
                itemBuilder:
                    (
                  context,
                  index,
                ) {
                  final dia =
                      index + 1;

                  final selecionado =
                      dia ==
                          diaMesSelecionado;

                  final hojeMesmo =
                      dia ==
                          DateTime
                              .now()
                              .day;

                  return Material(
                    color:
                        selecionado
                            ? const Color(
                                0xff1C9B58,
                              )
                            : Colors
                                .white,
                    borderRadius:
                        BorderRadius
                            .circular(
                      12,
                    ),
                    child:
                        InkWell(
                      borderRadius:
                          BorderRadius
                              .circular(
                        12,
                      ),
                      onTap:
                          () {
                        setState(
                          () {
                            diaMesSelecionado =
                                dia;
                          },
                        );
                      },
                      child:
                          Container(
                        alignment:
                            Alignment
                                .center,
                        decoration:
                            BoxDecoration(
                          borderRadius:
                              BorderRadius
                                  .circular(
                            12,
                          ),
                          border:
                              hojeMesmo &&
                                      !selecionado
                                  ? Border.all(
                                      color:
                                          const Color(
                                        0xff1C9B58,
                                      ),
                                      width:
                                          2,
                                    )
                                  : null,
                        ),
                        child:
                            Text(
                          '$dia',
                          style:
                              TextStyle(
                            color:
                                selecionado
                                    ? Colors
                                        .white
                                    : const Color(
                                        0xff28334D,
                                      ),
                            fontWeight:
                                FontWeight
                                    .w900,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(
              height: 16,
            ),

            // ==================================================
            // TOTAL
            // ==================================================

            Container(
              padding:
                  const EdgeInsets.all(
                18,
              ),
              decoration:
                  BoxDecoration(
                color:
                    const Color(
                  0xfffff1d1,
                ),
                borderRadius:
                    BorderRadius
                        .circular(
                  20,
                ),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor:
                        Color(
                      0xffffc857,
                    ),
                    child:
                        Icon(
                      Icons
                          .payments,
                      color:
                          Color(
                        0xff624800,
                      ),
                    ),
                  ),
                  const SizedBox(
                    width: 12,
                  ),
                  Column(
                    crossAxisAlignment:
                        CrossAxisAlignment
                            .start,
                    children: [
                      const Text(
                        'JUROS A RECEBER',
                        style:
                            TextStyle(
                          fontSize:
                              11,
                          fontWeight:
                              FontWeight
                                  .w900,
                        ),
                      ),
                      Text(
                        dinheiro(
                          totalJuros,
                        ),
                        style:
                            const TextStyle(
                          fontSize:
                              24,
                          fontWeight:
                              FontWeight
                                  .w900,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(
              height: 14,
            ),

            // ==================================================
            // CLIENTES
            // ==================================================

            if (clientesDoDia
                .isEmpty)
              const Card(
                child:
                    Padding(
                  padding:
                      EdgeInsets.all(
                    28,
                  ),
                  child:
                      Center(
                    child:
                        Text(
                      'Nenhuma cobrança neste dia.',
                    ),
                  ),
                ),
              ),

            ...clientesDoDia
                .map(
              (cliente) {
                final pago =
                    widget
                        .armazenamento
                        .estaPago(
                  cliente,
                  hoje,
                );

                return Card(
                  elevation:
                      0,
                  margin:
                      const EdgeInsets.only(
                    bottom: 10,
                  ),
                  child:
                      Padding(
                    padding:
                        const EdgeInsets.all(
                      15,
                    ),
                    child:
                        Column(
                      children: [

                        // NOME
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor:
                                  cliente.tipo ==
                                          TipoEmprestimo
                                              .semanal
                                      ? const Color(
                                          0xffE7EDFF,
                                        )
                                      : const Color(
                                          0xffE5F7ED,
                                        ),
                              child:
                                  Icon(
                                cliente.tipo ==
                                        TipoEmprestimo
                                            .semanal
                                    ? Icons
                                        .calendar_view_week
                                    : Icons
                                        .calendar_month,
                                color:
                                    cliente.tipo ==
                                            TipoEmprestimo
                                                .semanal
                                        ? const Color(
                                            0xff3157D5,
                                          )
                                        : const Color(
                                            0xff16884E,
                                          ),
                              ),
                            ),

                            const SizedBox(
                              width: 11,
                            ),

                            Expanded(
                              child:
                                  Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment
                                        .start,
                                children: [
                                  Text(
                                    cliente
                                        .nome,
                                    style:
                                        const TextStyle(
                                      fontSize:
                                          17,
                                      fontWeight:
                                          FontWeight
                                              .w900,
                                    ),
                                  ),
                                  Text(
                                    cliente.tipo ==
                                            TipoEmprestimo
                                                .semanal
                                        ? 'Empréstimo semanal'
                                        : 'Empréstimo mensal',
                                  ),
                                ],
                              ),
                            ),

                            PopupMenuButton<
                                String>(
                              onSelected:
                                  (opcao) async {
                                if (opcao ==
                                    'editar') {
                                  abrirCadastro(
                                    cliente:
                                        cliente,
                                  );
                                }

                                if (opcao ==
                                    'excluir') {
                                  await widget
                                      .armazenamento
                                      .excluirCliente(
                                    cliente,
                                  );
                                }
                              },
                              itemBuilder:
                                  (_) => const [
                                PopupMenuItem(
                                  value:
                                      'editar',
                                  child:
                                      Text(
                                    'Editar',
                                  ),
                                ),
                                PopupMenuItem(
                                  value:
                                      'excluir',
                                  child:
                                      Text(
                                    'Excluir',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),

                        const Divider(
                          height: 24,
                        ),

                        // VALORES
                        Row(
                          children: [
                            Expanded(
                              child:
                                  _InfoValor(
                                titulo:
                                    'EMPRESTADO',
                                valor:
                                    dinheiro(
                                  cliente
                                      .valorEmprestado,
                                ),
                              ),
                            ),
                            Expanded(
                              child:
                                  _InfoValor(
                                titulo:
                                    'JUROS',
                                valor:
                                    dinheiro(
                                  cliente
                                      .valorJuros,
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(
                          height: 12,
                        ),

                        // BOTÕES
                        Row(
                          children: [

                            Expanded(
                              child:
                                  OutlinedButton
                                      .icon(
                                onPressed:
                                    () {
                                  abrirWhatsApp(
                                    cliente
                                        .telefone,
                                  );
                                },
                                icon:
                                    const Icon(
                                  Icons.chat,
                                ),
                                label:
                                    const Text(
                                  'WhatsApp',
                                ),
                              ),
                            ),

                            const SizedBox(
                              width: 8,
                            ),

                            Expanded(
                              child:
                                  FilledButton
                                      .icon(
                                onPressed:
                                    () {
                                  widget
                                      .armazenamento
                                      .alternarPagamento(
                                    cliente,
                                    hoje,
                                  );
                                },
                                icon:
                                    Icon(
                                  pago
                                      ? Icons
                                          .check_circle
                                      : Icons
                                          .radio_button_unchecked,
                                ),
                                label:
                                    Text(
                                  pago
                                      ? 'PAGO'
                                      : 'MARCAR PAGO',
                                ),
                                style:
                                    FilledButton
                                        .styleFrom(
                                  backgroundColor:
                                      pago
                                          ? const Color(
                                              0xff1C9B58,
                                            )
                                          : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// INFORMAÇÃO DE VALOR
// ============================================================

class _InfoValor
    extends StatelessWidget {
  final String titulo;
  final String valor;

  const _InfoValor({
    required this.titulo,
    required this.valor,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Column(
      crossAxisAlignment:
          CrossAxisAlignment.start,
      children: [
        Text(
          titulo,
          style:
              const TextStyle(
            fontSize: 10,
            color: Colors.grey,
            fontWeight:
                FontWeight.bold,
          ),
        ),
        Text(
          valor,
          style:
              const TextStyle(
            fontSize: 17,
            fontWeight:
                FontWeight.w900,
          ),
        ),
      ],
    );
  }
}

// ============================================================
// TELA DE CADASTRO
// ============================================================

class TelaCadastro
    extends StatefulWidget {
  final AppStorage armazenamento;
  final Cliente? cliente;

  const TelaCadastro({
    super.key,
    required this.armazenamento,
    this.cliente,
  });

  @override
  State<TelaCadastro> createState() =>
      _TelaCadastroState();
}

class _TelaCadastroState
    extends State<TelaCadastro> {

  late TextEditingController
      nomeController;

  late TextEditingController
      telefoneController;

  late TextEditingController
      valorController;

  late TextEditingController
      jurosController;

  TipoEmprestimo tipo =
      TipoEmprestimo.semanal;

  int diaSemana = 1;
  int diaMes = 1;

  @override
  void initState() {
    super.initState();

    final cliente =
        widget.cliente;

    nomeController =
        TextEditingController(
      text: cliente?.nome ?? '',
    );

    telefoneController =
        TextEditingController(
      text:
          cliente?.telefone ?? '',
    );

    valorController =
        TextEditingController(
      text: cliente == null
          ? ''
          : cliente.valorEmprestado
              .toString(),
    );

    jurosController =
        TextEditingController(
      text: cliente == null
          ? ''
          : cliente.juros
              .toString(),
    );

    if (cliente != null) {
      tipo = cliente.tipo;
      diaSemana =
          cliente.diaSemana;
      diaMes =
          cliente.diaMes;
    }
  }

  @override
  void dispose() {
    nomeController.dispose();
    telefoneController.dispose();
    valorController.dispose();
    jurosController.dispose();

    super.dispose();
  }

  // ==========================================================
  // SALVAR
  // ==========================================================

  Future<void> salvar() async {
    final nome =
        nomeController.text.trim();

    final telefone =
        telefoneController.text.trim();

    final valor =
        double.tryParse(
              valorController.text
                  .replaceAll(
                ',',
                '.',
              ),
            ) ??
            0;

    final juros =
        double.tryParse(
              jurosController.text
                  .replaceAll(
                ',',
                '.',
              ),
            ) ??
            -1;

    if (nome.isEmpty) {
      erro(
        'Digite o nome da pessoa.',
      );
      return;
    }

    if (valor <= 0) {
      erro(
        'Digite o valor emprestado.',
      );
      return;
    }

    if (juros < 0) {
      erro(
        'Digite uma taxa de juros válida.',
      );
      return;
    }

    final novoCliente =
        Cliente(
      id: widget.cliente?.id ??
          DateTime.now()
              .microsecondsSinceEpoch
              .toString(),
      nome: nome,
      telefone: telefone,
      valorEmprestado:
          valor,
      juros: juros,
      tipo: tipo,
      diaSemana:
          diaSemana,
      diaMes:
          diaMes,
    );

    if (widget.cliente ==
        null) {
      await widget
          .armazenamento
          .adicionarCliente(
        novoCliente,
      );
    } else {
      await widget
          .armazenamento
          .editarCliente(
        novoCliente,
      );
    }

    if (mounted) {
      Navigator.pop(context);
    }
  }

  void erro(
    String mensagem,
  ) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(
      SnackBar(
        content:
            Text(mensagem),
      ),
    );
  }

  // ==========================================================
  // BUILD
  // ==========================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.cliente == null
              ? 'Novo empréstimo'
              : 'Editar empréstimo',
          style:
              const TextStyle(
            fontWeight:
                FontWeight.w900,
          ),
        ),
      ),

      body: ListView(
        padding:
            const EdgeInsets.all(
          16,
        ),
        children: [

          // NOME
          TextField(
            controller:
                nomeController,
            textCapitalization:
                TextCapitalization
                    .words,
            decoration:
                const InputDecoration(
              labelText:
                  'Nome da pessoa',
              prefixIcon:
                  Icon(
                Icons.person,
              ),
            ),
          ),

          const SizedBox(
            height: 12,
          ),

          // TELEFONE
          TextField(
            controller:
                telefoneController,
            keyboardType:
                TextInputType.phone,
            decoration:
                const InputDecoration(
              labelText:
                  'WhatsApp / telefone',
              hintText:
                  '5521999999999',
              prefixIcon:
                  Icon(
                Icons.phone,
              ),
            ),
          ),

          const SizedBox(
            height: 12,
          ),

          // VALOR
          TextField(
            controller:
                valorController,
            keyboardType:
                const TextInputType
                    .numberWithOptions(
              decimal: true,
            ),
            decoration:
                const InputDecoration(
              labelText:
                  'Valor emprestado',
              prefixText:
                  'R\$ ',
              prefixIcon:
                  Icon(
                Icons
                    .account_balance_wallet,
              ),
            ),
          ),

          const SizedBox(
            height: 12,
          ),

          // JUROS
          TextField(
            controller:
                jurosController,
            keyboardType:
                const TextInputType
                    .numberWithOptions(
              decimal: true,
            ),
            decoration:
                const InputDecoration(
              labelText:
                  'Juros',
              suffixText:
                  '%',
              prefixIcon:
                  Icon(
                Icons.percent,
              ),
            ),
          ),

          const SizedBox(
            height: 20,
          ),

          const Text(
            'TIPO DE EMPRÉSTIMO',
            style:
                TextStyle(
              fontWeight:
                  FontWeight.w900,
            ),
          ),

          const SizedBox(
            height: 10,
          ),

          SegmentedButton<
              TipoEmprestimo>(
            segments: const [
              ButtonSegment(
                value:
                    TipoEmprestimo
                        .semanal,
                label:
                    Text(
                  'SEMANAL',
                ),
                icon:
                    Icon(
                  Icons
                      .calendar_view_week,
                ),
              ),
              ButtonSegment(
                value:
                    TipoEmprestimo
                        .mensal,
                label:
                    Text(
                  'MENSAL',
                ),
                icon:
                    Icon(
                  Icons
                      .calendar_month,
                ),
              ),
            ],
            selected: {
              tipo,
            },
            onSelectionChanged:
                (
              selecionado,
            ) {
              setState(
                () {
                  tipo =
                      selecionado
                          .first;
                },
              );
            },
          ),

          const SizedBox(
            height: 22,
          ),

          if (tipo ==
              TipoEmprestimo
                  .semanal)
            _selecionarSemana()
          else
            _selecionarMes(),

          const SizedBox(
            height: 30,
          ),

          SizedBox(
            height: 55,
            child:
                FilledButton.icon(
              onPressed:
                  salvar,
              icon:
                  const Icon(
                Icons.save,
              ),
              label:
                  const Text(
                'SALVAR EMPRÉSTIMO',
                style:
                    TextStyle(
                  fontWeight:
                      FontWeight.w900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // SEMANA
  // ==========================================================

  Widget _selecionarSemana() {
    const nomes = [
      'SEG',
      'TER',
      'QUA',
      'QUI',
      'SEX',
      'SÁB',
      'DOM',
    ];

    return Column(
      crossAxisAlignment:
          CrossAxisAlignment
              .start,
      children: [

        const Text(
          'DIA DA COBRANÇA',
          style:
              TextStyle(
            fontWeight:
                FontWeight.w900,
          ),
        ),

        const SizedBox(
          height: 10,
        ),

        Wrap(
          spacing: 7,
          runSpacing: 7,
          children:
              List.generate(
            7,
            (index) {
              final dia =
                  index + 1;

              return ChoiceChip(
                label:
                    Text(
                  nomes[index],
                ),
                selected:
                    dia ==
                        diaSemana,
                onSelected:
                    (_) {
                  setState(
                    () {
                      diaSemana =
                          dia;
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  // ==========================================================
  // MÊS
  // ==========================================================

  Widget _selecionarMes() {
    return Column(
      crossAxisAlignment:
          CrossAxisAlignment
              .start,
      children: [

        const Text(
          'DIA DA COBRANÇA',
          style:
              TextStyle(
            fontWeight:
                FontWeight.w900,
          ),
        ),

        const SizedBox(
          height: 10,
        ),

        DropdownButtonFormField<
            int>(
          value: diaMes,
          decoration:
              const InputDecoration(
            labelText:
                'Dia do mês',
          ),
          items:
              List.generate(
            31,
            (index) {
              final dia =
                  index + 1;

              return DropdownMenuItem<
                  int>(
                value:
                    dia,
                child:
                    Text(
                  'Dia $dia',
                ),
              );
            },
          ),
          onChanged:
              (novoDia) {
            if (novoDia !=
                null) {
              setState(
                () {
                  diaMes =
                      novoDia;
                },
              );
            }
          },
        ),

        const SizedBox(
          height: 8,
        ),

        const Text(
          'Se escolher dia 31, nos meses que não possuem 31 dias a cobrança vai para o último dia daquele mês.',
          style:
              TextStyle(
            color:
                Colors.grey,
            fontSize:
                12,
          ),
        ),
      ],
    );
  }
}
