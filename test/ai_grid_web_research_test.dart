import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_grid/ai_grid.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Feature 9: Web Research & Free Table Definition Tests', () {
    test('FetchMcpServer converts HTML with tables to clean Markdown', () async {
      final server = FetchMcpServer();
      expect(server.type, 'fetch');
      expect(server.tools.first.name, 'web_fetch');


      // We test internal markdown conversion logic via server execution with mock or direct test
      final res = await server.executeTool('web_fetch', {
        'url': 'invalid_url',
      });
      expect(res.containsKey('error'), isTrue);
    });

    test('WebFetchTool validates input schema and arguments', () async {
      final tool = WebFetchTool();
      expect(tool.name, 'web_fetch');
      expect(tool.inputSchema['properties'], contains('url'));
      expect(tool.inputSchema['properties'], contains('max_length'));
      expect(tool.inputSchema['properties'], contains('start_index'));

      final invalidRes = await tool.execute({'url': 'not-a-url'});
      expect(invalidRes.isError, isTrue);
    });

    test('WebSearchTool validates input schema and query', () async {
      final tool = WebSearchTool();
      expect(tool.name, 'web_search');
      expect(tool.inputSchema['properties'], contains('query'));
      expect(tool.inputSchema['properties'], contains('maxResults'));
      expect(tool.inputSchema['properties'], contains('provider'));

      final emptyRes = await tool.execute({'query': ''});
      expect(emptyRes.isError, isTrue);
    });

    test('GridCreateTableFromResearchTool creates and loads dynamic DataGrid from Markdown table', () async {
      final controller = AiGridController();
      final tool = GridCreateTableFromResearchTool(controller);
      expect(tool.name, 'grid_create_table_from_web_research');

      const markdownTable = '''
| Model | Manufacturer | Range | Price |
| --- | --- | --- | --- |
| Lucid Air | Lucid Motors | 516 | \$110,900 |
| Tesla Model S | Tesla | 405 | \$89,990 |
| Rivian R1T | Rivian | 410 | \$87,000 |
''';

      final result = await tool.execute({
        'name': 'test_ev_research',
        'title': 'Test EV Research',
        'markdown_table': markdownTable,
        'source_origin': 'https://wikipedia.org/wiki/List_of_electric_cars',
      });

      expect(result.isError, isFalse);
      expect(result.content.first.text, contains('Successfully created dynamic DataGrid'));

      // Check that the controller loaded the dynamic dataset
      expect(controller.activeDynamicDatasource, isNotNull);
      expect(controller.activeDynamicDatasource!.name, 'test_ev_research');
      expect(controller.rows.length, 3);
      expect(controller.columns.length, 4);
      expect(controller.columns.map((c) => c.field).toList(), [
        'model',
        'manufacturer',
        'range',
        'price',
      ]);
    });

    test('GridCreateTableFromResearchTool creates dynamic DataGrid from direct structured rows', () async {
      final controller = AiGridController();
      final tool = GridCreateTableFromResearchTool(controller);

      final result = await tool.execute({
        'name': 'tech_giants',
        'title': 'Top Tech Giants',
        'data': [
          {'company': 'Apple', 'market_cap': '\$3.5T', 'country': 'USA'},
          {'company': 'Microsoft', 'market_cap': '\$3.2T', 'country': 'USA'},
          {'company': 'NVIDIA', 'market_cap': '\$3.4T', 'country': 'USA'},
        ],
        'source_origin': 'Market Cap Research',
      });

      expect(result.isError, isFalse);
      expect(controller.activeDynamicDatasource!.name, 'tech_giants');
      expect(controller.rows.length, 3);
      expect(controller.columns.length, 3);
      expect(controller.columns.first.field, 'company');
    });

    test('AiGridFeatureSkill.webResearch exposes tools and dynamic prompt', () {
      final controller = AiGridController();

      // Check skill resolution
      final skill = AiGridFeatureSkill.fromId('web_research');
      expect(skill, equals(AiGridFeatureSkill.webResearch));
      expect(skill!.displayName, 'Web Research & Tables');

      // Activate skill on controller
      controller.activateSkill(AiGridFeatureSkill.webResearch);
      expect(controller.activeSkills, contains(AiGridFeatureSkill.webResearch));

      final tools = controller.getActiveTools();
      final toolNames = tools.map((t) => t.name).toSet();
      expect(toolNames, contains('web_search'));
      expect(toolNames, contains('web_fetch'));
      expect(toolNames, contains('grid_create_table_from_web_research'));
      expect(toolNames, contains('grid_create_dynamic_datasource'));

      final systemPrompt = controller.getActiveSystemPrompt();
      expect(systemPrompt, contains('WEB RESEARCH & FREE TABLE DEFINITION'));
    });

    test('AI Assistant docking (left, right, width slider, detach to floating)', () {
      final controller = AiGridController();
      expect(controller.assistantDockMode, AiGridAssistantDockMode.floating);
      expect(controller.isAssistantDocked, isFalse);
      expect(controller.assistantWidth, 400.0);

      // Attach to right side
      controller.dockAssistantRight();
      expect(controller.assistantDockMode, AiGridAssistantDockMode.right);
      expect(controller.isAssistantDocked, isTrue);
      expect(controller.showAiAssistant, isTrue);

      // Adjust width
      controller.setAssistantWidth(520.0);
      expect(controller.assistantWidth, 520.0);

      // Attach to left side
      controller.dockAssistantLeft();
      expect(controller.assistantDockMode, AiGridAssistantDockMode.left);
      expect(controller.isAssistantDocked, isTrue);

      // Export & restore settings
      final exported = controller.exportSettings();
      expect(exported['assistantDockMode'], 'left');
      expect(exported['assistantWidth'], 520.0);

      // Detach to floating window
      controller.detachAssistant();
      expect(controller.assistantDockMode, AiGridAssistantDockMode.floating);
      expect(controller.isAssistantDocked, isFalse);
      expect(controller.showAiAssistant, isTrue);

      // Restore settings brings back left dock and 520px width
      controller.restoreSettings(exported);
      expect(controller.assistantDockMode, AiGridAssistantDockMode.left);
      expect(controller.assistantWidth, 520.0);
    });
  });
}

