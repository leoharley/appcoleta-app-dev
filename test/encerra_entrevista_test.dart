import 'package:flutter_test/flutter_test.dart';
import 'package:appcoleta/models/question.dart';
import 'package:appcoleta/services/conditional_logic_engine.dart';

Question pergunta(int id, {List<String> endOn = const []}) => Question.fromJson({
      'id': id,
      'questionnaire_id': 1,
      'question_text': 'P$id',
      'question_type': 'radio',
      'is_required': '1',
      'order_index': id,
      'validation': endOn.isEmpty ? null : {'end_on': endOn},
      'options': [
        {'id': id * 10 + 1, 'option_text': 'Sim', 'option_value': 'sim', 'order_index': 1},
        {'id': id * 10 + 2, 'option_text': 'Não', 'option_value': 'não', 'order_index': 2},
      ],
    });

void main() {
  final qs = [pergunta(1, endOn: ['não']), pergunta(2), pergunta(3)];

  test('resposta "Não" esconde as perguntas seguintes', () {
    final s = ConditionalLogicEngine.executeLogic(qs, {1: 'não'});
    expect(s[0]!.visible, isTrue);
    expect(s[1]!.visible, isFalse);
    expect(s[2]!.visible, isFalse);
    expect(s[1]!.required, isFalse);
    expect(ConditionalLogicEngine.validateResponses(qs, {1: 'não'}).isValid, isTrue);
  });

  test('resposta "Sim" segue normalmente', () {
    final s = ConditionalLogicEngine.executeLogic(qs, {1: 'sim'});
    expect(s.values.every((e) => e.visible), isTrue);
  });

  test('aceita o texto da alternativa e listas (múltipla escolha)', () {
    expect(qs[0].endsInterviewWith('Não'), isTrue);
    expect(qs[0].endsInterviewWith(['sim', 'não']), isTrue);
    expect(qs[0].endsInterviewWith('sim'), isFalse);
    expect(qs[1].endsInterviewWith('não'), isFalse);
  });
}
