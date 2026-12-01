import 'dart:convert';

import 'question_option.dart';
import 'conditional_logic.dart';

class Question {
  final int id;
  final int questionnaireId;
  final String questionText;
  final String questionType;
  final bool isRequired;
  final int orderIndex;
  final Map<String, dynamic>? conditionalLogic;
  final List<QuestionOption> options;

  /// Validação do editor (Prompt 8): min/max bloqueiam; soft_min/soft_max
  /// pedem confirmação; max_length limita texto.
  final Map<String, dynamic>? validation;

  /// Rodízio aleatório das opções (a ordem exibida é gravada na entrevista).
  final bool randomizeOptions;

  /// Disco digital: mostrar as opções em tela cheia ao entrevistado.
  final bool showCard;

  // Propriedades computadas para lógica condicional
  ConditionalLogic? _parsedLogic;

  Question({
    required this.id,
    required this.questionnaireId,
    required this.questionText,
    required this.questionType,
    required this.isRequired,
    required this.orderIndex,
    this.conditionalLogic,
    this.options = const [],
    this.validation,
    this.randomizeOptions = false,
    this.showCard = false,
  });

  /// Retorna a lógica condicional parseada
  ConditionalLogic? get parsedConditionalLogic {
    _parsedLogic ??= ConditionalLogic.fromJson(conditionalLogic);
    return _parsedLogic;
  }

  /// Verifica se a pergunta tem lógica condicional
  bool get hasConditionalLogic {
    return parsedConditionalLogic?.hasRules == true;
  }

  /// Verifica se tem regras de visibilidade
  bool get hasVisibilityRules {
    return parsedConditionalLogic?.visibility != null;
  }

  /// Verifica se tem regras de obrigatoriedade
  bool get hasRequiredRules {
    return parsedConditionalLogic?.required != null;
  }

  /// Retorna um resumo da lógica condicional para debug
  String get conditionalLogicSummary {
    final logic = parsedConditionalLogic;
    if (logic == null || !logic.hasRules) return 'Nenhuma lógica';

    final parts = <String>[];

    if (logic.visibility != null) {
      final condCount = logic.visibility!.conditions.length;
      final operator = logic.visibility!.operator;
      parts.add('Visibilidade: $condCount condição(ões) com $operator');
    }

    if (logic.required != null) {
      final condCount = logic.required!.conditions.length;
      final operator = logic.required!.operator;
      parts.add('Obrigatória: $condCount condição(ões) com $operator');
    }

    return parts.join(' | ');
  }

  // Método auxiliar para converter string em int
  static int _parseInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) {
      if (value.isEmpty || value == 'null') return 0;
      return int.tryParse(value) ?? 0;
    }
    return 0;
  }

  // Método auxiliar para converter string em bool (lidando com 't'/'f')
  static Map<String, dynamic>? _parseMap(dynamic value) {
    try {
      if (value is Map) return Map<String, dynamic>.from(value);
      if (value is String && value.trim().isNotEmpty) {
        final d = jsonDecode(value);
        if (d is Map) return Map<String, dynamic>.from(d);
      }
    } catch (_) {}
    return null;
  }

  /// Alternativas que encerram a entrevista (option_value), marcadas com o
  /// botão "Encerra" no editor do painel. Ex.: "Não aceita participar".
  List<String> get endOn {
    final v = validation?['end_on'];
    if (v is List) return v.map((e) => e.toString()).toList();
    return const [];
  }

  /// A resposta dada a esta pergunta encerra a entrevista?
  bool endsInterviewWith(dynamic response) {
    final ends = endOn;
    if (ends.isEmpty || response == null) return false;
    String n(dynamic s) =>
        s.toString().toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
    final alvo = <String>{};
    for (final e in ends) {
      alvo.add(n(e));
      for (final o in options) {
        if (o.optionValue != null && n(o.optionValue) == n(e)) {
          alvo.add(n(o.optionText));
        }
      }
    }
    final valores = response is List ? response : [response];
    return valores.any((r) => r != null && alvo.contains(n(r)));
  }

  double? validationNumber(String key) {
    final v = validation?[key];
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.replaceAll(',', '.'));
    return null;
  }

  static bool _parseBool(dynamic value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is String) {
      return value.toLowerCase() == 't' ||
          value.toLowerCase() == 'true' ||
          value == '1';
    }
    if (value is int) return value == 1;
    return false;
  }

  factory Question.fromJson(Map<String, dynamic> json) {
    print('📄 === PARSING QUESTION ===');
    print('📄 Question text: ${json['question_text']}');
    print('📄 Question type: ${json['question_type']}');
    print('📄 Full JSON: $json');

    try {
      // Parse das opções
      List<QuestionOption> optionsList = [];

      print('📘 Checking for options in JSON...');
      if (json['options'] != null) {
        final optionsData = json['options'];
        print('📘 Options data type: ${optionsData.runtimeType}');
        print('📘 Options data: $optionsData');

        if (optionsData is List) {
          print('📘 Found ${optionsData.length} options in list');

          for (int i = 0; i < optionsData.length; i++) {
            try {
              final optionData = optionsData[i];
              print('📘 Processing option $i: $optionData (type: ${optionData.runtimeType})');

              if (optionData is Map<String, dynamic>) {
                print('📘 Option $i keys: ${optionData.keys.toList()}');
                print('📘 Option $i text field: ${optionData['option_text']} or ${optionData['text']}');

                final option = QuestionOption.fromJson(optionData);
                optionsList.add(option);
                print('✅ Option $i parsed successfully: ${option.optionText}');
              } else {
                print('⚠️ Option $i is not a Map, it is: ${optionData.runtimeType}');
              }
            } catch (e, stackTrace) {
              print('❌ Error parsing option $i: $e');
              print('📋 Stack: $stackTrace');
              print('📋 Option data: ${optionsData[i]}');
            }
          }
        } else {
          print('⚠️ Options is not a List, it is: ${optionsData.runtimeType}');
        }
      } else {
        print('⚠️ NO OPTIONS FIELD IN JSON!');
      }

      // Parse da lógica condicional
      Map<String, dynamic>? conditionalLogicData;
      if (json['conditional_logic'] != null) {
        try {
          final dynamic rawValue = json['conditional_logic'];
          
          // Debug: verificar o tipo que está chegando
          print('🔍 Tipo recebido: ${rawValue.runtimeType}');
          print('🔍 Valor: $rawValue');
          
          if (rawValue is String && rawValue.isNotEmpty) {
            // Decodificar string JSON
            final decoded = jsonDecode(rawValue);
            conditionalLogicData = Map<String, dynamic>.from(decoded);
          } else if (rawValue is Map) {
            // Já é Map, converter para Map<String, dynamic>
            conditionalLogicData = Map<String, dynamic>.from(rawValue);
          }

          if (conditionalLogicData != null) {
            print('🔧 Lógica condicional processada: $conditionalLogicData');
          }
        } catch (e) {
          print('⚠️ Erro ao processar lógica condicional: $e');
          conditionalLogicData = null;
        }
      }

      final question = Question(
        id: _parseInt(json['id']),
        questionnaireId: _parseInt(json['questionnaire_id']),
        questionText: json['question_text']?.toString() ?? '',
        questionType: json['question_type']?.toString() ?? 'text',
        isRequired: _parseBool(json['is_required']),
        orderIndex: _parseInt(json['order_index']),
        conditionalLogic: conditionalLogicData,
        options: optionsList,
        validation: _parseMap(json['validation']),
        randomizeOptions: _parseBool(json['randomize_options']),
        showCard: _parseBool(json['show_card']),
      );

      print(
        '✅ Question parsed successfully: ${question.questionText} (type: ${question.questionType}, options: ${question.options.length}, hasLogic: ${question.hasConditionalLogic})',
      );

      // Debug da lógica condicional
      if (question.hasConditionalLogic) {
        print('🔧 Lógica condicional: ${question.conditionalLogicSummary}');
      }

      return question;
    } catch (e, stackTrace) {
      print('❌ Error in Question.fromJson: $e');
      print('📋 Stack trace: $stackTrace');
      print('📋 JSON data: $json');
      rethrow;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'questionnaire_id': questionnaireId,
      'question_text': questionText,
      'question_type': questionType,
      'is_required': isRequired,
      'order_index': orderIndex,
      'conditional_logic': conditionalLogic,
      'options': options.map((option) => option.toJson()).toList(),
      'validation': validation,
      'randomize_options': randomizeOptions,
      'show_card': showCard,
    };
  }

  /// Cria uma cópia da pergunta com novos valores
  Question copyWith({
    int? id,
    int? questionnaireId,
    String? questionText,
    String? questionType,
    bool? isRequired,
    int? orderIndex,
    Map<String, dynamic>? conditionalLogic,
    List<QuestionOption>? options,
    Map<String, dynamic>? validation,
    bool? randomizeOptions,
    bool? showCard,
  }) {
    return Question(
      id: id ?? this.id,
      questionnaireId: questionnaireId ?? this.questionnaireId,
      questionText: questionText ?? this.questionText,
      questionType: questionType ?? this.questionType,
      isRequired: isRequired ?? this.isRequired,
      orderIndex: orderIndex ?? this.orderIndex,
      conditionalLogic: conditionalLogic ?? this.conditionalLogic,
      options: options ?? this.options,
      validation: validation ?? this.validation,
      randomizeOptions: randomizeOptions ?? this.randomizeOptions,
      showCard: showCard ?? this.showCard,
    );
  }

  @override
  String toString() {
    return 'Question{id: $id, text: $questionText, type: $questionType, optionsCount: ${options.length}, hasLogic: $hasConditionalLogic}';
  }
}
