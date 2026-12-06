import 'dart:convert';

import 'package:anx_reader/utils/ai_reasoning_parser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:langchain_core/chat_models.dart';

void main() {
  group('splitReasoningEnvelope & composeReasoningEnvelope', () {
    test('returns plain answer when no <think> tags exist', () {
      final env = splitReasoningEnvelope('Hello world');
      expect(env.reasoningContent, isEmpty);
      expect(env.answerContent, 'Hello world');
      expect(
        composeReasoningEnvelope(
          answerContent: 'Hello world',
          reasoningContent: '',
        ),
        'Hello world',
      );
    });

    test('splits and recomposes reasoning and answer cleanly', () {
      const raw = '<think>Step 1\nStep 2</think>\nFinal answer';
      final env = splitReasoningEnvelope(raw);
      expect(env.reasoningContent, 'Step 1\nStep 2');
      expect(env.answerContent, 'Final answer');

      final composed = composeReasoningEnvelope(
        answerContent: env.answerContent,
        reasoningContent: env.reasoningContent,
      );
      expect(composed, raw);
    });

    test('handles reasoning-only content without trailing newline', () {
      expect(
        composeReasoningEnvelope(
          answerContent: '',
          reasoningContent: 'Thinking...',
        ),
        '<think>Thinking...</think>',
      );
    });

    test('joins multiple <think> blocks with newline', () {
      final env = splitReasoningEnvelope(
        '<think>First</think>Hello <think>Second</think>world',
      );
      expect(env.reasoningContent, 'First\nSecond');
      expect(env.answerContent, 'Hello world');
    });
  });

  group('chatMessageDisplayContent & assistantMessageFromDisplayContent', () {
    test('round-trips AIChatMessage with reasoningContent', () {
      final msg = assistantMessageFromDisplayContent(
        '<think>Internal plan</think>\nVisible reply',
      );
      expect(msg.reasoningContent, 'Internal plan');
      expect(msg.content, 'Visible reply');
      expect(
        chatMessageDisplayContent(msg),
        '<think>Internal plan</think>\nVisible reply',
      );
    });

    test('returns plain content for HumanChatMessage', () {
      final human = ChatMessage.humanText('Hi');
      expect(chatMessageDisplayContent(human), 'Hi');
    });
  });

  group('parseReasoningContent', () {
    test('parses reasoning, tool-step with base64 attributes, and answer', () {
      final inputB64 = base64Encode(utf8.encode('{"q":"dune"}'));
      final outputB64 = base64Encode(utf8.encode('Found 3 results'));
      final raw =
          "<think>Plan<tool-step name='search_book' status='DONE' input_b64='$inputB64' output_b64='$outputB64' /></think>"
          'Here is the answer.';

      final parsed = parseReasoningContent(raw);
      expect(parsed.hasReplies, isTrue);
      expect(parsed.hasToolSteps, isTrue);
      expect(parsed.reasoningTimeline.length, 2);
      expect(parsed.answerTimeline.length, 1);
      expect(parsed.answerTimeline.first.text, 'Here is the answer.');

      final step = parsed.toolSteps.single;
      expect(step.name, 'search_book');
      expect(step.status, 'done');
      expect(step.input, '{"q":"dune"}');
      expect(step.output, 'Found 3 results');
    });

    test('parses think-block tags inside answer section as reasoning', () {
      final raw = "<think-block text='Hidden%20thought' />Visible";
      final parsed = parseReasoningContent(raw);
      expect(parsed.reasoningTimeline.single.text, 'Hidden thought');
      expect(parsed.answerTimeline.single.text, 'Visible');
    });
  });
}
