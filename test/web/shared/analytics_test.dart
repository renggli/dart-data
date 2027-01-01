@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:checks/checks.dart';
import 'package:test/scaffolding.dart';

import '../../../web/shared/analytics.dart';

typedef _GtagCall = ({
  String command,
  String eventName,
  Map<Object?, Object?> params,
});

void main() {
  late JSAny? originalGtag;
  late List<_GtagCall> calls;

  setUp(() {
    originalGtag = globalContext['gtag'];
    calls = [];
  });

  tearDown(() {
    globalContext['gtag'] = originalGtag;
  });

  void installMockGtag() {
    globalContext['gtag'] =
        ((JSString command, JSString eventName, JSAny? params) {
          final dartParams = params.dartify();
          calls.add((
            command: command.toDart,
            eventName: eventName.toDart,
            params: dartParams as Map<Object?, Object?>,
          ));
        }).toJS;
  }

  group('trackAction', () {
    test('does nothing when gtag is unset', () {
      globalContext['gtag'] = null;
      trackAction(ActionType.button, 'zoom_in', group: 'plot');
      check(calls).isEmpty;
    });

    test('does nothing when gtag is not a function', () {
      globalContext['gtag'] = 'not a function'.toJS;
      trackAction(ActionType.button, 'zoom_in', group: 'plot');
      check(calls).isEmpty;
    });

    test('omits content_group when group is null', () {
      installMockGtag();
      trackAction(ActionType.button, 'zoom_in');
      check(calls).length.equals(1);
      final call = calls.single;
      check(call.command).equals('event');
      check(call.eventName).equals('select_content');
      check(call.params)
          .deepEquals({'content_type': 'button', 'content_id': 'zoom_in'});
    });

    test('includes content_group when group is provided', () {
      installMockGtag();
      trackAction(ActionType.menu, 'file_export', group: 'file');
      check(calls).length.equals(1);
      final call = calls.single;
      check(call.command).equals('event');
      check(call.eventName).equals('select_content');
      check(call.params).deepEquals({
        'content_type': 'menu',
        'content_id': 'file_export',
        'content_group': 'file',
      });
    });

    test('emits enum name as content_type for every ActionType', () {
      installMockGtag();
      for (final type in ActionType.values) {
        trackAction(type, 'test_action');
      }
      check(calls).length.equals(ActionType.values.length);
      for (var i = 0; i < ActionType.values.length; i++) {
        check(calls[i].params['content_type'])
            .equals(ActionType.values[i].name);
      }
    });
  });

  group('toAnalyticsId', () {
    test('normalizes camelCase, PascalCase, kebab-case, and punctuation', () {
      check(toAnalyticsId('plotVectorField3D')).equals('plot_vector_field3d');
      check(toAnalyticsId('NormalDistribution')).equals('normal_distribution');
      check(toAnalyticsId('bessel-waves')).equals('bessel_waves');
      check(toAnalyticsId('  HTTPResponseCode!  '))
          .equals('http_response_code');
    });
  });
}
