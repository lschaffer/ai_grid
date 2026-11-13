import 'dart:convert';
import 'dart:io' as io;

import 'package:flutter/foundation.dart';

import '../data/excel_table_parser.dart';

import 'package:material_ui/material_ui.dart';
import 'package:dart_mcp_core/dart_mcp_core.dart';

import '../config/ai_grid_dynamic_storage.dart';
import '../controllers/ai_grid_controller.dart';
import '../data/web_table_fetcher.dart';
import '../models/ai_grid_column.dart';
import '../models/ai_grid_conditional_format.dart';
import '../models/ai_grid_dynamic_datasource.dart';
import '../models/ai_grid_pivot.dart';
import '../models/ai_grid_smart_column.dart';
import '../models/ai_grid_data_auditor.dart';
import '../models/ai_grid_view_mode.dart';
import '../models/ai_grid_feature_skill.dart';
import 'web_research_tools.dart';

/// Exposes all local tools and skill manifest for [AiGrid] control via MCP.
class AiGridSkill {
  AiGridSkill._();

  static const String skillName = 'ai_grid_control';
  static const String skillDescription =
      'Controls an interactive AI DataGrid: inspect schema, filter (supports multi-column AND), calculate exact metrics without hallucinations, sort, group, search, show/hide columns, create dynamic grids from files or web GET, and reset tabular data.';

  /// Returns modular [SkillDefinition]s mapped by [AiGridFeatureSkill].
  static Map<AiGridFeatureSkill, SkillDefinition> getSkillDefinitions(
    AiGridController controller,
  ) {
    return {
      AiGridFeatureSkill.core: SkillDefinition(
        name: AiGridFeatureSkill.core.id,
        description: AiGridFeatureSkill.core.description,
        isAlwaysOn: true,
        systemPrompt: _coreSystemPrompt,
        tools: [
          GridGetSchemaTool(controller),
          GridGetStateTool(controller),
          GridGetSampleTool(controller),
          GridCalculateTool(controller),
          GridSetFilterTool(controller),
          GridClearFiltersTool(controller),
          GridSearchTool(controller),
          GridSortTool(controller),
          GridGroupTool(controller),
          GridSetColumnVisibilityTool(controller),
          GridResetTool(controller),
          ExportTool(controller),
          GridExportTool(controller),
          GridGoToPageTool(controller),
          GridGetPaginationTool(controller),
          GridExportSettingsTool(controller),
          GridRestoreSettingsTool(controller),
        ],
      ),
      AiGridFeatureSkill.pivot: SkillDefinition(
        name: AiGridFeatureSkill.pivot.id,
        description: AiGridFeatureSkill.pivot.description,
        isAlwaysOn: false,
        systemPrompt: _pivotSystemPrompt,
        tools: [
          GridCreatePivotTableTool(controller),
          GridResetPivotTableTool(controller),
        ],
      ),
      AiGridFeatureSkill.dynamicGrid: SkillDefinition(
        name: AiGridFeatureSkill.dynamicGrid.id,
        description: AiGridFeatureSkill.dynamicGrid.description,
        isAlwaysOn: false,
        systemPrompt: _dynamicGridSystemPrompt,
        tools: [
          GridCreateDynamicDatasourceTool(controller),
          GridListDatasourcesTool(controller),
          GridLoadDatasourceTool(controller),
          GridDeleteDatasourceTool(controller),
          GridFetchWebDataTool(controller),
          WebFetchTool(),
          WebSearchTool(),
          GridCreateTableFromResearchTool(controller),
          GridExportDatasourceYamlTool(controller),
        ],
      ),
      AiGridFeatureSkill.conditionalFormatting: SkillDefinition(
        name: AiGridFeatureSkill.conditionalFormatting.id,
        description: AiGridFeatureSkill.conditionalFormatting.description,
        isAlwaysOn: false,
        systemPrompt: _conditionalFormattingSystemPrompt,
        tools: [
          GridSetConditionalFormatTool(controller),
          GridClearConditionalFormatsTool(controller),
        ],
      ),
      AiGridFeatureSkill.rangeSelection: SkillDefinition(
        name: AiGridFeatureSkill.rangeSelection.id,
        description: AiGridFeatureSkill.rangeSelection.description,
        isAlwaysOn: false,
        systemPrompt: _rangeSelectionSystemPrompt,
        tools: [
          GridGetSelectedRangeTool(controller),
          GridSelectRangeTool(controller),
        ],
      ),
      AiGridFeatureSkill.smartColumns: SkillDefinition(
        name: AiGridFeatureSkill.smartColumns.id,
        description: AiGridFeatureSkill.smartColumns.description,
        isAlwaysOn: false,
        systemPrompt: _smartColumnsSystemPrompt,
        tools: [
          GridAddSmartColumnTool(controller),
          GridRunSmartColumnsTool(controller),
        ],
      ),
      AiGridFeatureSkill.masterDetail: SkillDefinition(
        name: AiGridFeatureSkill.masterDetail.id,
        description: AiGridFeatureSkill.masterDetail.description,
        isAlwaysOn: false,
        systemPrompt: _masterDetailSystemPrompt,
        tools: [
          GridToggleRowDetailTool(controller),
          GridExpandAllDetailsTool(controller),
          GridCollapseAllDetailsTool(controller),
          GridGetDetailStatusTool(controller),
        ],
      ),
      AiGridFeatureSkill.excelImport: SkillDefinition(
        name: AiGridFeatureSkill.excelImport.id,
        description: AiGridFeatureSkill.excelImport.description,
        isAlwaysOn: false,
        systemPrompt: _excelImportSystemPrompt,
        tools: [
          GridImportExcelTool(controller),
        ],
      ),
      AiGridFeatureSkill.dataAuditor: SkillDefinition(
        name: AiGridFeatureSkill.dataAuditor.id,
        description: AiGridFeatureSkill.dataAuditor.description,
        isAlwaysOn: false,
        systemPrompt: _dataAuditorSystemPrompt,
        tools: [
          GridAuditDataTool(controller),
          GridApplyDataCleanseTool(controller),
        ],
      ),
      AiGridFeatureSkill.cardView: SkillDefinition(
        name: AiGridFeatureSkill.cardView.id,
        description: AiGridFeatureSkill.cardView.description,
        isAlwaysOn: false,
        systemPrompt: _cardViewSystemPrompt,
        tools: [
          GridSetViewModeTool(controller),
          GridExecuteContextActionTool(controller),
        ],
      ),
      AiGridFeatureSkill.webResearch: SkillDefinition(
        name: AiGridFeatureSkill.webResearch.id,
        description: AiGridFeatureSkill.webResearch.description,
        isAlwaysOn: false,
        systemPrompt: _webResearchSystemPrompt,
        tools: [
          WebSearchTool(),
          WebFetchTool(),
          GridCreateTableFromResearchTool(controller),
          GridCreateDynamicDatasourceTool(controller),
          GridListDatasourcesTool(controller),
          GridLoadDatasourceTool(controller),
          GridFetchWebDataTool(controller),
        ],
      ),
    };
  }

  /// Creates MCP tools bound to the provided [controller], respecting [activeSkills].
  ///
  /// If [activeSkills] is null, defaults to [controller.activeSkills].
  /// When [enableDynamicSkillToggling] is true, appends [ActivateSkillsTool]
  /// and [DeactivateSkillsTool] so the agent can autonomously activate
  /// capabilities on-demand.
  static List<McpLocalTool> createTools(
    AiGridController controller, {
    Set<AiGridFeatureSkill>? activeSkills,
    bool enableDynamicSkillToggling = true,
  }) {
    final effectiveSkills = activeSkills ?? controller.activeSkills;
    final definitions = getSkillDefinitions(controller);

    final tools = <McpLocalTool>[];

    // Always include core tools
    final coreDef = definitions[AiGridFeatureSkill.core];
    if (coreDef != null) {
      tools.addAll(coreDef.tools);
    }

    // Add tools for active feature skills
    for (final skill in effectiveSkills) {
      if (skill == AiGridFeatureSkill.core) continue;
      final def = definitions[skill];
      if (def != null) {
        tools.addAll(def.tools);
      }
    }

    // Dynamic skill toggling tools
    if (enableDynamicSkillToggling) {
      final availableSkills = AiGridFeatureSkill.values
          .where((s) => !effectiveSkills.contains(s))
          .map((s) => s.id)
          .toList();

      tools.add(
        ActivateSkillsTool(
          availableSkills: availableSkills,
          onActivate: (skillNames) async {
            return controller.activateSkillsByName(skillNames);
          },
        ),
      );

      tools.add(
        DeactivateSkillsTool(
          onDeactivate: (skillNames) async {
            return controller.deactivateSkillsByName(skillNames);
          },
        ),
      );
    }

    return tools;
  }

  /// Dynamically assembles the system prompt from only active skills.
  static String getSystemPrompt({
    Set<AiGridFeatureSkill>? activeSkills,
    bool includeSkillGuide = true,
  }) {
    final effectiveSkills = activeSkills ?? Set.from(AiGridFeatureSkill.values);
    final buffer = StringBuffer();

    buffer.writeln('You are an expert data analyst assistant embedded directly in an interactive DataGrid.');
    buffer.writeln('Use the available tools to help the user explore, filter, sort, group, show or hide columns, calculate metrics, and analyze tabular data.');
    buffer.writeln('Always start by checking the schema or current state if you need context on column names and values.');
    buffer.writeln();

    // Core prompt
    buffer.writeln(_coreSystemPrompt);

    // Feature skill prompts
    if (effectiveSkills.contains(AiGridFeatureSkill.pivot)) {
      buffer.writeln(_pivotSystemPrompt);
    }
    if (effectiveSkills.contains(AiGridFeatureSkill.dynamicGrid)) {
      buffer.writeln(_dynamicGridSystemPrompt);
    }
    if (effectiveSkills.contains(AiGridFeatureSkill.conditionalFormatting)) {
      buffer.writeln(_conditionalFormattingSystemPrompt);
    }
    if (effectiveSkills.contains(AiGridFeatureSkill.rangeSelection)) {
      buffer.writeln(_rangeSelectionSystemPrompt);
    }
    if (effectiveSkills.contains(AiGridFeatureSkill.smartColumns)) {
      buffer.writeln(_smartColumnsSystemPrompt);
    }
    if (effectiveSkills.contains(AiGridFeatureSkill.masterDetail)) {
      buffer.writeln(_masterDetailSystemPrompt);
    }
    if (effectiveSkills.contains(AiGridFeatureSkill.excelImport)) {
      buffer.writeln(_excelImportSystemPrompt);
    }
    if (effectiveSkills.contains(AiGridFeatureSkill.dataAuditor)) {
      buffer.writeln(_dataAuditorSystemPrompt);
    }
    if (effectiveSkills.contains(AiGridFeatureSkill.cardView)) {
      buffer.writeln(_cardViewSystemPrompt);
    }
    if (effectiveSkills.contains(AiGridFeatureSkill.webResearch)) {
      buffer.writeln(_webResearchSystemPrompt);
    }

    if (includeSkillGuide) {
      final activeList = effectiveSkills.map((s) => '`${s.id}` (${s.displayName})').join(', ');
      final inactive = AiGridFeatureSkill.values.where((s) => !effectiveSkills.contains(s)).toList();
      final inactiveList = inactive.isEmpty
          ? 'none (all active)'
          : inactive.map((s) => '`${s.id}` (${s.displayName})').join(', ');

      buffer.writeln('''
DYNAMIC SKILL ACTIVATION:
You have access to modular feature skills that can be toggled on-demand:
- Active skills: $activeList
- Inactive skills available to activate: $inactiveList
If the user asks for a capability belonging to an inactive skill (e.g. pivot tables, Excel import, data auditor, card view, smart columns), you can dynamically activate it using `activate_skills(skills: ["<skill_id>"])`.
When done or to reduce context usage, you can deactivate skills using `deactivate_skills(skills: ["<skill_id>"])`.
''');
    }

    buffer.writeln('Confirm the actions and calculations clearly and concisely to the user. Do not append extra explanatory notes like "(active filters joined by AND)" or "(joined by AND)".');

    return buffer.toString();
  }

  static const String _coreSystemPrompt = '''
CORE DATAGRID CONTROLS:
• When the user asks to calculate, average, mean, sum, total, minimum, maximum, count, or median (e.g. "calculate avg sale amount", "what is the total profit", "calculate average discount by category"), ALWAYS use the `grid_calculate` tool. DO NOT calculate numbers in your head or hallucinate math. The grid engine calculates exact values in Dart.

IMPORTANT RULES FOR FILTERS:
• When the user specifies multiple filter conditions on DIFFERENT columns (e.g. "filter region South and Category Furniture"), use `grid_set_filter` with the `filters` array to apply ALL conditions joined by AND.
• When the user specifies OR / IN / one-of conditions on the SAME column (e.g. "filter city New York or Denver", "region South or West", "cities in Paris, London, Berlin"):
  ALWAYS use `grid_set_filter` with `operator: "inList"` and `value: ["New York", "Denver"]` (or `value: "New York, Denver"`).
• For negative conditions (e.g. "not Furniture", "Category not equals Furniture", "exclude South"), use operator "not equals" or "does not contain".

IMPORTANT RULES FOR SORTING:
• When the user asks to sort by multiple columns, use `grid_sort` with the `sorts` array parameter.

IMPORTANT RULES FOR EXPORTING:
• When the user asks to export, download, or save table or grid data (e.g. "export table", "export data", "export grid", "export to excel", "export to xlsx", "download data", "save table"):
  ALWAYS call the `export` tool.
  This triggers the platform "Save As..." dialog so the user can select their output directory and enter their desired filename, exporting cleanly to Excel (.xlsx) using FitGrid's native XLSX engine.
• For legacy or programmatic raw CSV/JSON downloads, `grid_export` is also available.

IMPORTANT RULES FOR COLUMN VISIBILITY:
• When the user says "show fields X, Y, Z" or "only show columns A, B" or "display columns A, B, C":
  Use `grid_set_column_visibility` with `showOnly: ["X", "Y", "Z"]`. This will automatically HIDE all other columns and display only the requested ones!
• When the user asks to hide specific columns (e.g. "hide column X"), use `hideColumns: ["X"]` or `column: "X", visible: false`.
• When the user asks to restore or show all columns, use `grid_reset`.
''';

  static const String _pivotSystemPrompt = '''
PIVOT MATRIX & CHARTS:
• When the user asks to create, build, or convert into a pivot table (e.g. "create a pivot table - rows (order id, order date), columns country, city, segment, data (sales - type: sum, discount - type avg)" or "pivot by category with sum of profit"):
  ALWAYS use the `grid_create_pivot_table` tool!
  - Map requested row dimensions to `rows: ["..."]`
  - Map requested column dimensions to `columns: ["..."]`
  - Map numeric metrics to `data: [{"column": "sales", "aggregation": "sum"}, {"column": "discount", "aggregation": "average"}]`
  - Set `showChart: true` to auto-create an interactive chart beside the table.
• When the user asks to exit, close, or switch back from pivot mode to the normal table (e.g. "switch back to normal table mode", "exit pivot"), use `grid_reset_pivot_table`.
''';

  static const String _dynamicGridSystemPrompt = '''
DYNAMIC DATAGRIDS & INGESTION:
• When the user attaches a file, document, PDF, or image/screenshot and asks to create a grid/table from it (e.g. "create datagrid from attached file", "extract table from picture/pdf and create editable grid, name is monthly sales"):
  1. Inspect the attached document or image to find tabular data.
  2. Determine column names and detect appropriate types ('text', 'number', 'currency', 'date', 'boolean').
  3. Formulate the model columns and row data array.
  4. Invoke `grid_create_dynamic_datasource` with:
     - `name`: sanitised datasource name (e.g. "monthly_sales")
     - `model`: the column list (with fields, titles, types, editable: true)
     - `data`: the extracted rows array
     - `source_type`: 'file' or 'clipboard'
• When the user asks to fetch data from a web URL (e.g. "fetch webpage from https://... and extract data into grid"):
  Use `grid_fetch_web_data` with the url. If table data is extracted, it will automatically register it as a read-only dynamic DataGrid.
• To list or switch between saved dynamic datasets, use `grid_list_datasources` and `grid_load_datasource`.
• To export datasource schema to YAML, use `grid_export_datasource_yaml`.
''';

  static const String _conditionalFormattingSystemPrompt = '''
CONDITIONAL FORMATTING:
• Use `grid_set_conditional_format` to create visual rules:
  - `type`: "dataBar", "highlight", or "colorScale"
  - `field`: Target column field name
  - For data bars: specify `color` (hex string, e.g. "#107C41")
  - For highlight: specify `operator` ("greaterThan", "lessThan", "equals", "between", "contains") and `value`, `color`, `textColor`
  - For colorScale: specify 2 or 3 colors for min, mid, and max
• Use `grid_clear_conditional_formats` to remove all or specific formatting rules.
''';

  static const String _rangeSelectionSystemPrompt = '''
CELL SELECTION & RANGE TOOLS:
• CRITICAL: "SELECT", "SELECT CELLS", "HIGHLIGHT CELLS", "RANGE SELECTION" mean selecting interactive cells on the canvas using `grid_select_range`.
  DO NOT use `grid_set_filter` when the user asks to "select" or "highlight" cells! Filtering hides rows from view, whereas selecting highlights cells on the canvas, opens the selection summary in the status bar, and enables Excel copy/paste.
• When the user asks to "select low margin cells", "select lowest margin", "select high margin cells", "select highest profit", "select sales cells", "select negative values":
  ALWAYS use `grid_select_range` with semantic arguments:
  - `field`: The column name (e.g. "margin", "profit", "sales")
  - `condition`: "lowest", "highest", "lessThan", "greaterThan", or "negative"
  - `targetValue`: Numeric threshold if specified (e.g. 0.20 or 0)
  - `count`: Number of rows to select (e.g. 3, 5, or omitted for defaults)
• When the user specifies rectangular cell coordinates or column ranges (e.g. "select rows 0 to 3 for Q1 to Q2 revenue", "select all cells"):
  Use `grid_select_range` with `startRow`, `startColumn`, `endRow`, `endColumn`.
• When the user asks for "selected cells summary" or "what is the sum/avg of selected cells":
  Use `grid_get_selected_range` to inspect active selection stats.
''';

  static const String _smartColumnsSystemPrompt = '''
AI SMART / SYNTHESIZED COLUMNS:
• When the user asks to add or create a column that analyzes, classifies, scores, summarizes, or translates existing row data (e.g. "add a sentiment column based on feedback", "create an urgency column from P1 to P4 based on issue", "add a column summarizing each row", "translate comments to Spanish"):
  ALWAYS use `grid_add_smart_column`!
  - `field`: clean column identifier (e.g. "sentiment", "urgency", "summary", "translated_notes")
  - `title`: descriptive column header title (e.g. "AI Sentiment", "Urgency")
  - `promptTemplate`: the instruction with `{field_name}` placeholders (e.g. "Classify sentiment of '{feedback}' as Positive, Neutral, or Negative")
  - `options`: optional list of allowed category strings if constrained (e.g. ["Positive", "Neutral", "Negative"])
  - `autoRun`: true to start evaluation immediately
• When the user asks to "run smart columns", "evaluate AI columns", "re-run smart column analysis", or "synthesize values":
  Use `grid_run_smart_columns`.
''';

  static const String _masterDetailSystemPrompt = '''
MASTER-DETAIL CHILD ROWS:
• Use `grid_toggle_row_detail` with `rowIndex` to expand or collapse child details for an individual row.
• Use `grid_expand_all_details` to expand all row details across the grid.
• Use `grid_collapse_all_details` to collapse all open row details.
• Use `grid_get_detail_status` to inspect which rows currently have open detail views.
''';

  static const String _excelImportSystemPrompt = '''
EXCEL WORKBOOK IMPORT:
• When the user asks to import, inspect, or load an Excel (.xlsx/.xls) workbook (e.g. "import excel file", "load sales.xlsx"):
  ALWAYS use `grid_import_excel`!
  - To check sheet names first without loading, set `inspectOnly: true`.
  - To load a specific sheet, specify `sheetName`.
''';

  static const String _dataAuditorSystemPrompt = '''
DATA QUALITY AUDITING & CLEANING:
• When the user asks to "audit data", "check data health", "find duplicates", "find dirty numbers", "detect outliers", "inspect quality", or "check data hygiene":
  ALWAYS use `grid_audit_data`.
  This analyzes the dataset and returns an overall health score (0-100), issue counts, affected rows, and sample dirty values.
• When the user asks to "clean data", "fix dirty data", "remove duplicates", "fix dates", "clean currency", "impute missing values", or "auto clean":
  ALWAYS use `grid_apply_data_cleanse`.
  - Use `action: "clean_all"` when asked to clean everything or fix all anomalies.
  - Or use specific actions: "remove_duplicates", "clean_numbers", "standardize_dates", "trim_whitespace", "impute_missing", "cap_outliers".
''';

  static const String _cardViewSystemPrompt = '''
VIEW MODES & CONTEXTUAL ACTIONS:
• When the user asks to change or toggle the view mode (e.g. "switch to card view", "show as cards", "mobile view", "switch to grid", "table view"):
  ALWAYS use `grid_set_view_mode` with `view_mode`: "grid", "card", or "toggle".
• When the user asks to trigger a contextual AI action on a specific record (e.g. "ask AI about order ORD-102", "draft email from row 3", "explain sales value in row 2", "filter similar records"):
  Use `grid_execute_context_action` with `action` ("ask_ai", "draft_message", "explain_value", "filter_similar", "copy_cell", "copy_row") and `row_index`.
''';

  static const String _webResearchSystemPrompt = '''
WEB RESEARCH & FREE TABLE DEFINITION:
• When the user asks to research a topic, discover data, find comparisons, or create a table from the web:
  1. Call `web_search` AT MOST ONCE (or twice if needed) with a natural language query to find relevant URLs, articles, and rankings. DO NOT loop calling `web_search` repeatedly!
  2. If a relevant URL is found, you may call `web_fetch` once on that URL to retrieve web page contents as Markdown, OR synthesize the structured dataset directly from the search snippets and your verified domain knowledge.
  3. Extract or construct the tabular records into structured rows (`data`: array of JSON objects) and column definitions (`columns`: array of `{field, title, type: "text"|"number"|"currency"|"date"|"boolean"}`) or a `markdown_table` string.
  4. Immediately call `grid_create_table_from_web_research` with `name`, `title`, and `data` (or `markdown_table`) to instantiate, persist, and display the table in the interactive DataGrid.
• When the user gives a URL directly (e.g. "create table from https://..."):
  Call `grid_create_table_from_web_research` with `url` (or call `web_fetch` first and pass the extracted `markdown_table` or `data` to `grid_create_table_from_web_research`).
• CRITICAL: Never finish a web research request without calling `grid_create_table_from_web_research` so the table is rendered in the DataGrid!
''';

  /// Default backwards-compatible system prompt assembling all skills.
  static String get defaultSystemPrompt => getSystemPrompt();

  /// Creates a SkillManifest representing the AI Grid skill.
  static SkillManifest createSkillManifest(AiGridController controller) {
    final tools = createTools(controller);
    return SkillManifest(
      name: skillName,
      description: skillDescription,
      version: '1.1.0',
      systemPrompt: defaultSystemPrompt,
      tools: tools
          .map(
            (t) => SkillToolDeclaration(
              name: t.name,
              description: t.description,
              inputSchema: t.inputSchema,
            ),
          )
          .toList(),
    );
  }
}

class GridGetSchemaTool extends McpLocalTool {
  final AiGridController controller;
  GridGetSchemaTool(this.controller);

  @override
  String get name => 'grid_get_schema';

  @override
  String get description =>
      'Returns the grid column schema (field names, titles, data types, groupable/sortable/filterable flags).';

  @override
  Map<String, dynamic> get inputSchema => {'type': 'object', 'properties': {}};

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final schema = controller.getSchemaSummary();
    return MCPToolResult(
      content: [MCPContent(type: 'text', text: jsonEncode(schema))],
    );
  }
}

class GridGetStateTool extends McpLocalTool {
  final AiGridController controller;
  GridGetStateTool(this.controller);

  @override
  String get name => 'grid_get_state';

  @override
  String get description =>
      'Returns current grid state (active grouping, active filters, active sorting, search query, filtered row count, visible/hidden columns, sortedColumns).';

  @override
  Map<String, dynamic> get inputSchema => {'type': 'object', 'properties': {}};

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final state = controller.getStateSummary();
    return MCPToolResult(
      content: [MCPContent(type: 'text', text: jsonEncode(state))],
    );
  }
}

class GridGetSampleTool extends McpLocalTool {
  final AiGridController controller;
  GridGetSampleTool(this.controller);

  @override
  String get name => 'grid_get_sample_data';

  @override
  String get description =>
      'Fetches a sample of the data rows (up to 10 rows) to see actual values and format.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'limit': {
        'type': 'integer',
        'description': 'Number of rows to return (default: 5, max: 10)',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final rawLimit = arguments['limit'];
    final limit = (rawLimit is num)
        ? rawLimit.toInt()
        : int.tryParse(rawLimit?.toString() ?? '') ?? 5;
    final samples = await controller.getSampleData(limit: limit.clamp(1, 10));
    return MCPToolResult(
      content: [MCPContent(type: 'text', text: jsonEncode(samples))],
    );
  }
}

class GridCalculateTool extends McpLocalTool {
  final AiGridController controller;
  GridCalculateTool(this.controller);

  @override
  String get name => 'grid_calculate';

  @override
  String get description =>
      'Performs in-built mathematical calculations (average, sum, min, max, count, median) over column values accurately without LLM hallucinations. Can optionally group results by another column.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'required': ['field', 'operation'],
    'properties': {
      'field': {
        'type': 'string',
        'description': 'The numeric column field or title to calculate over (e.g. "Sales", "Profit", "Quantity", "Discount").',
      },
      'operation': {
        'type': 'string',
        'enum': ['average', 'sum', 'min', 'max', 'count', 'median'],
        'description': 'The mathematical calculation to perform.',
      },
      'filteredOnly': {
        'type': 'boolean',
        'description': 'If true, calculates over currently filtered rows (default true). If false, calculates over all rows.',
      },
      'groupBy': {
        'type': 'string',
        'description': 'Optional column to group calculations by (e.g. "Category", "Region", "Segment").',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final field = arguments['field'] as String;
    final op = arguments['operation'] as String;
    final filteredOnly = arguments['filteredOnly'] as bool? ?? true;
    final groupBy = arguments['groupBy'] as String?;

    final result = controller.calculate(
      field: field,
      operation: op,
      filteredOnly: filteredOnly,
      groupBy: groupBy,
    );

    if (result['error'] != null) {
      return MCPToolResult(
        isError: true,
        content: [MCPContent(type: 'text', text: result['error'].toString())],
      );
    }

    String summaryText;
    if (result['results'] != null) {
      final groupMap = result['results'] as Map<String, dynamic>;
      final lines = groupMap.entries
          .map(
            (e) =>
                '• ${e.key}: ${e.value['formatted']} (${e.value['count']} items)',
          )
          .join('\n');
      summaryText =
          '${result['operation'].toString().toUpperCase()} of ${result['columnTitle']} grouped by ${result['groupedBy']}:\n$lines';
    } else {
      summaryText =
          'The ${result['operation']} of ${result['columnTitle']} is ${result['formatted']} (calculated across ${result['count']} rows).';
    }

    return MCPToolResult(
      content: [MCPContent(type: 'text', text: summaryText)],
    );
  }
}

class GridSetFilterTool extends McpLocalTool {
  final AiGridController controller;
  GridSetFilterTool(this.controller);

  @override
  String get name => 'grid_set_filter';

  @override
  String get description =>
      'Filters the grid by column. Supports single or multiple filters joined with AND. For OR / IN filters on a single column (e.g. city New York or Denver), use operator "inList" with an array or comma-separated values. Supported operators: contains, equals, not equals, does not contain, startsWith, endsWith, greaterThan, lessThan, inList, between, isEmpty, isNotEmpty.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'column': {
        'type': 'string',
        'description':
            'The field name of the column (e.g. Region, Category, Sales).',
      },
      'operator': {
        'type': 'string',
        'enum': [
          'contains',
          'equals',
          'not equals',
          'does not contain',
          'startsWith',
          'endsWith',
          'greaterThan',
          'lessThan',
          'inList',
          'oneOf',
          'in',
          'or',
          'between',
          'isEmpty',
          'isNotEmpty',
        ],
        'description': 'Filter operator to apply. Use "inList" or "or" for matching one of multiple values.',
      },
      'value': {'description': 'The filter value to match against.'},
      'filters': {
        'type': 'array',
        'description': 'List of multiple filter conditions to apply simultaneously (joined by AND). E.g. [{"column": "Region", "operator": "equals", "value": "South"}, {"column": "Category", "operator": "equals", "value": "Furniture"}]',
        'items': {
          'type': 'object',
          'required': ['column', 'operator', 'value'],
          'properties': {
            'column': {'type': 'string'},
            'operator': {'type': 'string'},
            'value': {},
          },
        },
      },
      'replace': {
        'type': 'boolean',
        'description': 'If true, replaces all existing filters. Default is false (appends to active filters with AND).',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final filters = arguments['filters'] as List<dynamic>?;
    final replace = arguments['replace'] as bool? ?? false;

    if (filters != null && filters.isNotEmpty) {
      final list = filters
          .map((f) => Map<String, dynamic>.from(f as Map))
          .toList();
      controller.setFilters(list, replace: replace);
      final desc = list
          .map(
            (f) =>
                '${f['column'] ?? f['field']} ${f['operator']} "${f['value']}"',
          )
          .join(' AND ');
      return MCPToolResult(
        content: [MCPContent(type: 'text', text: 'Filters applied: $desc.')],
      );
    }

    final column = arguments['column'] as String?;
    if (column != null && column.isNotEmpty) {
      final op = (arguments['operator'] as String?) ?? 'contains';
      final value = arguments['value'];

      if (replace) {
        controller.setFilters([
          {'column': column, 'operator': op, 'value': value},
        ], replace: true);
      } else {
        controller.setFilter(column, operator: op, value: value);
      }

      return MCPToolResult(
        content: [
          MCPContent(
            type: 'text',
            text: 'Filter applied: $column $op "$value".',
          ),
        ],
      );
    }

    return MCPToolResult(
      isError: true,
      content: [
        MCPContent(
          type: 'text',
          text: 'Either "column", "operator", "value" or "filters" array must be provided.',
        ),
      ],
    );
  }
}

class GridClearFiltersTool extends McpLocalTool {
  final AiGridController controller;
  GridClearFiltersTool(this.controller);

  @override
  String get name => 'grid_clear_filters';

  @override
  String get description =>
      'Clears all applied column filters or a specific column filter.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'column': {
        'type': 'string',
        'description': 'Optional specific column to clear filter from. If omitted, clears all filters.',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final column = arguments['column'] as String?;
    if (column != null && column.isNotEmpty) {
      controller.removeFilter(column);
      return MCPToolResult(
        content: [
          MCPContent(
            type: 'text',
            text: 'Filter cleared for column "$column".',
          ),
        ],
      );
    } else {
      controller.clearAllFilters();
      return MCPToolResult(
        content: [
          MCPContent(type: 'text', text: 'All column filters cleared.'),
        ],
      );
    }
  }
}

class GridSearchTool extends McpLocalTool {
  final AiGridController controller;
  GridSearchTool(this.controller);

  @override
  String get name => 'grid_search';

  @override
  String get description =>
      'Performs a global search across all columns. Pass empty string to clear search.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'query': {
        'type': 'string',
        'description':
            'Search string to filter rows across all columns. Empty to clear.',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final query = arguments['query'] as String? ?? '';
    controller.search(query);
    return MCPToolResult(
      content: [
        MCPContent(
          type: 'text',
          text: query.isEmpty
              ? 'Global search cleared.'
              : 'Global search applied for: "$query".',
        ),
      ],
    );
  }
}

class GridSortTool extends McpLocalTool {
  final AiGridController controller;
  GridSortTool(this.controller);

  @override
  String get name => 'grid_sort';

  @override
  String get description =>
      'Sorts the grid by one or more columns in ascending or descending order. Supports multi-column sorting.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'column': {
        'type': 'string',
        'description':
            'Single column field name to sort by (e.g. Region, Sales).',
      },
      'descending': {
        'type': 'boolean',
        'description':
            'True for descending sort, false for ascending (default: false).',
      },
      'append': {
        'type': 'boolean',
        'description': 'If true, appends this column to existing sorts (multi-column sorting). Default is false.',
      },
      'sorts': {
        'type': 'array',
        'description': 'Ordered list of column sort definitions for multi-column sorting. E.g. [{"column": "Region", "descending": false}, {"column": "Sales", "descending": true}].',
        'items': {
          'type': 'object',
          'required': ['column'],
          'properties': {
            'column': {'type': 'string'},
            'descending': {'type': 'boolean'},
          },
        },
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final sorts = arguments['sorts'] as List<dynamic>?;
    if (sorts != null && sorts.isNotEmpty) {
      final configs = sorts
          .map((s) => Map<String, dynamic>.from(s as Map))
          .toList();
      controller.multiSort(configs);
      final descList = configs
          .map(
            (c) =>
                '${c['column'] ?? c['field']} (${(c['descending'] == true) ? 'desc' : 'asc'})',
          )
          .join(', ');
      return MCPToolResult(
        content: [
          MCPContent(type: 'text', text: 'Grid multi-sorted by: $descList.'),
        ],
      );
    }

    final column = arguments['column'] as String?;
    if (column != null && column.isNotEmpty) {
      final descending = arguments['descending'] as bool? ?? false;
      final append = arguments['append'] as bool? ?? false;
      controller.sort(column, descending: descending, append: append);
      return MCPToolResult(
        content: [
          MCPContent(
            type: 'text',
            text:
                'Grid sorted by "$column" ${descending ? "descending" : "ascending"}${append ? " (appended to multi-sort)" : ""}.',
          ),
        ],
      );
    }

    controller.clearSorting();
    return MCPToolResult(
      content: [MCPContent(type: 'text', text: 'Grid sorting cleared.')],
    );
  }
}

class GridGroupTool extends McpLocalTool {
  final AiGridController controller;
  GridGroupTool(this.controller);

  @override
  String get name => 'grid_group';

  @override
  String get description =>
      'Configures multi-level hierarchical grouping by one or more column field names.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'required': ['columns'],
    'properties': {
      'columns': {
        'type': 'array',
        'items': {'type': 'string'},
        'description': 'Ordered list of column fields to group by. Empty array removes all grouping.',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final cols = (arguments['columns'] as List? ?? []).cast<String>();
    controller.setGrouping(cols);
    return MCPToolResult(
      content: [
        MCPContent(
          type: 'text',
          text: cols.isEmpty
              ? 'Grouping cleared.'
              : 'Grid grouped by: ${cols.join(", ")}.',
        ),
      ],
    );
  }
}

class GridSetColumnVisibilityTool extends McpLocalTool {
  final AiGridController controller;
  GridSetColumnVisibilityTool(this.controller);

  @override
  String get name => 'grid_set_column_visibility';

  @override
  String get description =>
      'Shows or hides columns in the DataGrid. Can show/hide a single column or multiple columns at once.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'column': {
        'type': 'string',
        'description': 'The field name of the column to show or hide.',
      },
      'visible': {
        'type': 'boolean',
        'description': 'True to show the column, false to hide it.',
      },
      'visibility': {
        'type': 'object',
        'description':
            'Optional map of column fields to boolean visibility values.',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final column = arguments['column'] as String?;
    final visible = arguments['visible'] as bool? ?? true;
    final visibility = arguments['visibility'] as Map<String, dynamic>?;

    if (visibility != null) {
      final map = visibility.map((k, v) => MapEntry(k, v as bool));
      controller.setColumnsVisibility(map);
      return MCPToolResult(
        content: [
          MCPContent(
            type: 'text',
            text: 'Updated visibility for columns: ${jsonEncode(map)}',
          ),
        ],
      );
    }

    if (column != null && column.isNotEmpty) {
      controller.setColumnVisibility(column, visible);
      return MCPToolResult(
        content: [
          MCPContent(
            type: 'text',
            text: 'Column "$column" is now ${visible ? "visible" : "hidden"}.',
          ),
        ],
      );
    }

    return MCPToolResult(
      isError: true,
      content: [
        MCPContent(
          type: 'text',
          text: 'Either "column" and "visible" or "visibility" map must be provided.',
        ),
      ],
    );
  }
}

class GridResetTool extends McpLocalTool {
  final AiGridController controller;
  GridResetTool(this.controller);

  @override
  String get name => 'grid_reset';

  @override
  String get description =>
      'Resets all grouping, filters, search query, column visibility, and sorting back to initial defaults.';

  @override
  Map<String, dynamic> get inputSchema => {'type': 'object', 'properties': {}};

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    controller.reset();
    return MCPToolResult(
      content: [
        MCPContent(type: 'text', text: 'Grid reset to initial default state.'),
      ],
    );
  }
}

/// MCP tool to export current grid data to Excel (.xlsx) using FitGrid's XLSX engine
/// and prompt the user with a native Save As... dialog to select output directory and filename.
class ExportTool extends McpLocalTool {
  final AiGridController controller;
  ExportTool(this.controller);

  @override
  String get name => 'export';

  @override
  String get description =>
      'Exports current grid data to Excel (.xlsx) using FitGrid and opens the platform Save As... dialog to select output directory and filename. Works on Web, Desktop (Windows, macOS, Linux), and Mobile (Android, iOS).';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'fileName': {
        'type': 'string',
        'description': 'Optional initial filename without extension (e.g. "sales_report"). Defaults to grid_export_<timestamp>.',
      },
      'includeHeaders': {
        'type': 'boolean',
        'description': 'Whether to include column headers as the first row. Defaults to true.',
      },
      'selectedOnly': {
        'type': 'boolean',
        'description': 'Whether to export only selected rows instead of all visible rows. Defaults to false.',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    try {
      final fileName = arguments['fileName'] as String?;
      final includeHeaders = (arguments['includeHeaders'] as bool?) ?? true;
      final selectedOnly = (arguments['selectedOnly'] as bool?) ?? false;

      final savedPath = await controller.exportTableWithSaveDialog(
        fileName: fileName,
        includeHeaders: includeHeaders,
        selectedOnly: selectedOnly,
      );

      if (savedPath == null || savedPath.isEmpty) {
        return MCPToolResult(
          content: [
            MCPContent(
              type: 'text',
              text: 'Export cancelled by user (file was not saved).',
            ),
          ],
        );
      }

      return MCPToolResult(
        content: [
          MCPContent(
            type: 'text',
            text:
                'Table successfully exported to Excel (.xlsx)! Saved to: $savedPath',
          ),
        ],
      );
    } catch (e) {
      return MCPToolResult(
        isError: true,
        content: [MCPContent(type: 'text', text: 'Failed to export table: $e')],
      );
    }
  }
}

/// MCP tool to export current grid data to CSV or JSON.
class GridExportTool extends McpLocalTool {
  final AiGridController controller;
  GridExportTool(this.controller);

  @override
  String get name => 'grid_export';

  @override
  String get description =>
      'Exports grid data to XLSX, CSV, TSV, or JSON and downloads/saves the file. Supports specifying custom format, column selection, and CSV separator.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'format': {
        'type': 'string',
        'description': 'Export file format: "xlsx", "csv", "tsv", or "json". Defaults to "xlsx".',
        'enum': ['xlsx', 'csv', 'tsv', 'json'],
      },
      'columns': {
        'type': 'array',
        'items': {'type': 'string'},
        'description': 'Optional list of column titles or field names to include in export. If omitted, all visible columns are exported.',
      },
      'includeHeaders': {
        'type': 'boolean',
        'description':
            'Whether to include column header row. Defaults to true.',
      },
      'separator': {
        'type': 'string',
        'description': 'Delimiter character for CSV format (e.g. ",", ";", "\t"). Defaults to ",".',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    try {
      final format = (arguments['format'] as String?) ?? 'csv';
      final columnsRaw = arguments['columns'] as List<dynamic>?;
      final columns = columnsRaw?.map((e) => e.toString()).toList();
      final includeHeaders = (arguments['includeHeaders'] as bool?) ?? true;
      final separator = (arguments['separator'] as String?) ?? ',';

      final savedPath = await controller.exportGrid(
        format: format,
        columns: columns,
        includeHeaders: includeHeaders,
        separator: separator,
      );

      return MCPToolResult(
        content: [
          MCPContent(
            type: 'text',
            text:
                'Grid successfully exported as ${format.toUpperCase()}! File saved: $savedPath',
          ),
        ],
      );
    } catch (e) {
      return MCPToolResult(
        isError: true,
        content: [MCPContent(type: 'text', text: 'Failed to export grid: $e')],
      );
    }
  }
}

/// MCP Tool allowing the AI Assistant to navigate pages.
class GridGoToPageTool extends McpLocalTool {
  final AiGridController controller;
  GridGoToPageTool(this.controller);

  @override
  String get name => 'grid_go_to_page';

  @override
  String get description =>
      'Navigates pagination on the grid to a specific page number or relative direction ("next", "previous", "first", "last").';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'page': {
        'type': 'integer',
        'description': 'Target page number (1-based index).',
      },
      'direction': {
        'type': 'string',
        'enum': ['next', 'previous', 'first', 'last'],
        'description': 'Relative page move direction.',
      },
      'pageSize': {
        'type': 'integer',
        'description': 'Optional new page size to set.',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final pageSize = arguments['pageSize'] as int?;
    if (pageSize != null && pageSize > 0) {
      controller.setPageSize(pageSize);
    }

    final page = arguments['page'] as int?;
    final direction = arguments['direction'] as String?;

    if (page != null) {
      controller.setPage(page);
    } else if (direction != null) {
      final cur = controller.page;
      final total = controller.totalPage;
      switch (direction.toLowerCase()) {
        case 'next':
          controller.setPage(cur + 1);
          break;
        case 'previous':
          controller.setPage(cur > 1 ? cur - 1 : 1);
          break;
        case 'first':
          controller.setPage(1);
          break;
        case 'last':
          controller.setPage(total);
          break;
      }
    }

    return MCPToolResult(
      content: [
        MCPContent(
          type: 'text',
          text: jsonEncode({
            'status': 'success',
            'currentPage': controller.page,
            'totalPage': controller.totalPage,
            'pageSize': controller.pageSize,
          }),
        ),
      ],
    );
  }
}

/// MCP Tool allowing the AI Assistant to query pagination status.
class GridGetPaginationTool extends McpLocalTool {
  final AiGridController controller;
  GridGetPaginationTool(this.controller);

  @override
  String get name => 'grid_get_pagination_status';

  @override
  String get description =>
      'Returns current pagination state: current page, total pages, page size, and whether pagination is active.';

  @override
  Map<String, dynamic> get inputSchema => {'type': 'object', 'properties': {}};

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    return MCPToolResult(
      content: [
        MCPContent(
          type: 'text',
          text: jsonEncode({
            'isPaginated': controller.isPaginated,
            'currentPage': controller.page,
            'totalPage': controller.totalPage,
            'pageSize': controller.pageSize,
          }),
        ),
      ],
    );
  }
}

/// MCP Tool allowing the AI Assistant to export current grid configuration settings.
class GridExportSettingsTool extends McpLocalTool {
  final AiGridController controller;
  GridExportSettingsTool(this.controller);

  @override
  String get name => 'grid_export_settings';

  @override
  String get description =>
      'Exports the current grid settings (visible columns, grouping, sorts, filters, column filter row) as a JSON string.';

  @override
  Map<String, dynamic> get inputSchema => {'type': 'object', 'properties': {}};

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final settingsJson = controller.exportSettingsJson();
    return MCPToolResult(
      content: [MCPContent(type: 'text', text: settingsJson)],
    );
  }
}

/// MCP Tool allowing the AI Assistant to restore grid settings from a JSON string or settings map.
class GridRestoreSettingsTool extends McpLocalTool {
  final AiGridController controller;
  GridRestoreSettingsTool(this.controller);

  @override
  String get name => 'grid_restore_settings';

  @override
  String get description =>
      'Restores grid configuration (visible columns, grouping, sorts, filters) from a settings JSON string or object.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'settingsJson': {
        'type': 'string',
        'description': 'JSON string containing grid settings.',
      },
      'settings': {
        'type': 'object',
        'description': 'Settings object containing visibleColumns, groupColumns, sorts, filters.',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final jsonStr = arguments['settingsJson'] as String?;
    final settingsMap = arguments['settings'] as Map<String, dynamic>?;

    if (jsonStr != null && jsonStr.isNotEmpty) {
      controller.restoreSettingsJson(jsonStr);
      return MCPToolResult(
        content: [
          MCPContent(
            type: 'text',
            text: 'Grid settings restored successfully from JSON.',
          ),
        ],
      );
    } else if (settingsMap != null) {
      controller.restoreSettings(settingsMap);
      return MCPToolResult(
        content: [
          MCPContent(
            type: 'text',
            text: 'Grid settings restored successfully from settings map.',
          ),
        ],
      );
    } else {
      return MCPToolResult(
        isError: true,
        content: [
          MCPContent(
            type: 'text',
            text: 'Please provide either "settingsJson" or "settings".',
          ),
        ],
      );
    }
  }
}

class GridCreatePivotTableTool extends McpLocalTool {
  final AiGridController controller;
  GridCreatePivotTableTool(this.controller);

  @override
  String get name => 'grid_create_pivot_table';

  @override
  String get description =>
      'Transforms the table into an aggregated Pivot Table on the fly with optional side-by-side Chart. Define row dimensions, column dimensions, and measure metrics (sum, count, average, min, max).';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'rows': {
        'type': 'array',
        'items': {'type': 'string'},
        'description': 'Field names or column titles to use as vertical row dimensions (e.g. ["order_id", "order_date"] or ["category", "sub_category"]).',
      },
      'columns': {
        'type': 'array',
        'items': {'type': 'string'},
        'description': 'Optional field names or column titles to expand as horizontal columns (e.g. ["country", "city", "segment"] or ["region"]).',
      },
      'data': {
        'type': 'array',
        'items': {
          'type': 'object',
          'properties': {
            'column': {
              'type': 'string',
              'description': 'Field name or column title',
            },
            'aggregation': {
              'type': 'string',
              'enum': ['sum', 'count', 'average', 'min', 'max'],
              'description': 'Aggregation type: sum (default), count, average (avg), min, or max',
            },
            'label': {'type': 'string', 'description': 'Optional custom label'},
          },
          'required': ['column'],
        },
        'description': 'Numeric measure fields to aggregate in cells.',
      },
      'values': {
        'type': 'array',
        'items': {'type': 'object'},
        'description': 'Alias for data.',
      },
      'showChart': {
        'type': 'boolean',
        'description':
            'Whether to display the side-by-side pivot chart (default true).',
      },
      'chartType': {
        'type': 'string',
        'enum': ['groupedBar', 'column', 'line', 'pie'],
        'description': 'Chart visualization type: groupedBar (default), column, line, or pie.',
      },
      'showTotals': {
        'type': 'boolean',
        'description': 'Whether to display grand totals (default true).',
      },
    },
    'required': ['rows'],
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final rawRows =
        (arguments['rows'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];
    final rawCols =
        (arguments['columns'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];
    final rawData =
        (arguments['data'] as List<dynamic>?) ??
        (arguments['values'] as List<dynamic>?) ??
        [];

    if (rawRows.isEmpty) {
      return MCPToolResult(
        isError: true,
        content: [
          MCPContent(
            type: 'text',
            text: 'Please specify at least one row dimension field.',
          ),
        ],
      );
    }

    final valueConfigs = <AiGridPivotValueConfig>[];
    for (final item in rawData) {
      if (item is Map<String, dynamic>) {
        final colName = (item['column'] ?? item['field'] ?? item['id'])
            ?.toString();
        if (colName != null && colName.isNotEmpty) {
          final aggStr = (item['aggregation'] ?? item['type'])?.toString();
          valueConfigs.add(
            AiGridPivotValueConfig(
              columnId: colName,
              aggregation: AiGridPivotAggregation.fromString(aggStr),
              label: item['label']?.toString(),
            ),
          );
        }
      }
    }

    if (valueConfigs.isEmpty) {
      valueConfigs.add(
        const AiGridPivotValueConfig(
          columnId: 'count',
          aggregation: AiGridPivotAggregation.count,
        ),
      );
    }

    final showChart = arguments['showChart'] as bool? ?? true;
    final chartType = AiGridPivotChartType.fromString(
      arguments['chartType'] as String?,
    );
    final showTotals = arguments['showTotals'] as bool? ?? true;

    final config = AiGridPivotConfig(
      rowFieldIds: rawRows,
      columnFieldIds: rawCols,
      values: valueConfigs,
      showColumnTotals: showTotals,
      showChart: showChart,
      chartType: chartType,
    );

    try {
      controller.setPivot(config);
      final colCount = controller.columns.length;
      final rowCount = controller.fitController?.data.rows.length ?? 0;

      final colsSummary = rawCols.isNotEmpty
          ? '; Columns: ${rawCols.join(", ")}'
          : '';
      final measuresSummary = valueConfigs
          .map((v) => '${v.columnId} (${v.aggregation.displayName})')
          .join(', ');
      final chartSummary = showChart
          ? ' Pivot chart (${chartType.displayName}) is enabled.'
          : '';

      return MCPToolResult(
        content: [
          MCPContent(
            type: 'text',
            text:
                'Pivot Table created successfully: $rowCount summary rows across $colCount columns (Rows: ${rawRows.join(", ")}$colsSummary; Measures: $measuresSummary).$chartSummary',
          ),
        ],
      );
    } catch (e) {
      return MCPToolResult(
        isError: true,
        content: [
          MCPContent(type: 'text', text: 'Failed to create pivot table: $e'),
        ],
      );
    }
  }
}

class GridResetPivotTableTool extends McpLocalTool {
  final AiGridController controller;
  GridResetPivotTableTool(this.controller);

  @override
  String get name => 'grid_reset_pivot_table';

  @override
  String get description =>
      'Exits pivot mode and returns the grid to the original standard editable table view.';

  @override
  Map<String, dynamic> get inputSchema => {'type': 'object', 'properties': {}};

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    if (!controller.isPivotActive) {
      return MCPToolResult(
        content: [
          MCPContent(
            type: 'text',
            text: 'Grid is already in standard table mode.',
          ),
        ],
      );
    }

    controller.clearPivot();
    return MCPToolResult(
      content: [
        MCPContent(
          type: 'text',
          text:
              'Pivot mode deactivated. Restored standard editable table view.',
        ),
      ],
    );
  }
}

class GridCreateDynamicDatasourceTool extends McpLocalTool {
  final AiGridController controller;
  GridCreateDynamicDatasourceTool(this.controller);

  @override
  String get name => 'grid_create_dynamic_datasource';

  @override
  String get description =>
      'Creates, persists, and activates a dynamic DataGrid dataset from structured rows and a column model definition.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'name': {
        'type': 'string',
        'description': 'Unique identifier for the datasource (e.g. monthly_sales, product_inventory).',
      },
      'title': {
        'type': 'string',
        'description': 'Display title for the datasource.',
      },
      'model': {
        'description': 'Column definitions as a list of objects or a YAML/JSON string. Each column has field, title, type (text, number, currency, date, boolean), and optional editable (bool).',
      },
      'data': {
        'type': 'array',
        'description': 'Array of JSON row maps matching the column fields.',
        'items': {'type': 'object'},
      },
      'source_type': {
        'type': 'string',
        'description': 'Source of data: file, web, or clipboard.',
      },
      'source_origin': {
        'type': 'string',
        'description': 'Original filename or URL.',
      },
      'is_readonly': {
        'type': 'boolean',
        'description': 'Whether the dataset is read-only. Defaults to false.',
      },
    },
    'required': ['name', 'model', 'data'],
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final rawName = arguments['name']?.toString().trim() ?? '';
    if (rawName.isEmpty) {
      return MCPToolResult.error('Parameter "name" is required.');
    }
    final name = rawName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '_');
    final title = arguments['title']?.toString() ?? name;
    final isReadonly = arguments['is_readonly'] as bool? ?? false;
    final sourceType = arguments['source_type']?.toString() ?? 'file';
    final sourceOrigin = arguments['source_origin']?.toString();

    // 1. Parse model columns
    List<AiGridDynamicColumnModel> columns = [];
    final rawModel = arguments['model'];
    if (rawModel is List) {
      columns = rawModel
          .map(
            (c) => AiGridDynamicColumnModel.fromJson(
              Map<String, dynamic>.from(c as Map),
            ),
          )
          .toList();
    } else if (rawModel is Map) {
      final cols = rawModel['columns'] as List? ?? [];
      columns = cols
          .map(
            (c) => AiGridDynamicColumnModel.fromJson(
              Map<String, dynamic>.from(c as Map),
            ),
          )
          .toList();
    } else if (rawModel is String) {
      try {
        final parsed = rawModel.trim().startsWith('{')
            ? jsonDecode(rawModel)
            : AiGridDynamicModel.fromYamlString(rawModel);
        if (parsed is AiGridDynamicModel) {
          columns = parsed.columns;
        } else if (parsed is Map) {
          final cols = parsed['columns'] as List? ?? [];
          columns = cols
              .map(
                (c) => AiGridDynamicColumnModel.fromJson(
                  Map<String, dynamic>.from(c as Map),
                ),
              )
              .toList();
        }
      } catch (e) {
        return MCPToolResult.error('Failed to parse column model: $e');
      }
    }

    // 2. Parse data rows
    final rawData = arguments['data'];
    if (rawData is! List) {
      return MCPToolResult.error(
        'Parameter "data" must be an array of row objects.',
      );
    }
    final rows = rawData
        .map((r) => Map<String, dynamic>.from(r as Map))
        .toList();

    // If no columns provided, infer from first row
    if (columns.isEmpty && rows.isNotEmpty) {
      for (final key in rows.first.keys) {
        columns.add(
          AiGridDynamicColumnModel(
            field: key,
            title: key,
            type: AiGridColumnType.text,
            editable: !isReadonly,
          ),
        );
      }
    }

    final modelName = '${name}_mdl.yaml';
    final datasourceName = '$name.json';
    final now = DateTime.now();

    final dynamicModel = AiGridDynamicModel(
      modelName: modelName,
      datasourceName: datasourceName,
      title: title,
      isReadonly: isReadonly,
      sourceType: sourceType,
      sourceOrigin: sourceOrigin,
      createdAt: now,
      columns: columns,
    );

    final descriptor = AiGridDynamicDescriptor(
      name: name,
      modelName: modelName,
      datasourceName: datasourceName,
      title: title,
      sourceType: sourceType,
      sourceOrigin: sourceOrigin,
      isReadonly: isReadonly,
      createdAt: now,
      updatedAt: now,
      rowCount: rows.length,
    );

    // Save to persistence
    await AiGridDynamicStorage.saveDatasource(
      descriptor: descriptor,
      model: dynamicModel,
      rows: rows,
    );

    // Load into interactive controller
    controller.loadDynamicDatasource(
      descriptor,
      dynamicModel.toColumns(),
      rows,
    );

    return MCPToolResult.text(
      'Successfully created dynamic datasource "$name" ($title) with ${rows.length} rows and ${columns.length} columns. '
      'Model saved as "$modelName" and data as "$datasourceName". Grid is now displaying this dataset.',
    );
  }
}

class GridListDatasourcesTool extends McpLocalTool {
  final AiGridController controller;
  GridListDatasourcesTool(this.controller);

  @override
  String get name => 'grid_list_datasources';

  @override
  String get description =>
      'Lists all saved dynamic DataGrid datasources, their row counts, origins, and active status.';

  @override
  Map<String, dynamic> get inputSchema => {'type': 'object', 'properties': {}};

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final list = await AiGridDynamicStorage.listDatasources();
    final activeName = controller.activeDynamicDatasource?.name;

    if (list.isEmpty) {
      return MCPToolResult.text(
        'No dynamic datasources currently saved in storage.',
      );
    }

    final buffer = StringBuffer();
    buffer.writeln('Saved Dynamic Datasources (${list.length}):');
    for (final d in list) {
      final isActive = d.name == activeName ? ' [ACTIVE]' : '';
      final ro = d.isReadonly ? ' (Read-only)' : '';
      buffer.writeln(
        '• "${d.name}" ($isActive$ro): ${d.rowCount} rows, source: ${d.sourceType} (${d.sourceOrigin ?? 'unspecified'}), created: ${d.createdAt.toIso8601String().substring(0, 10)}',
      );
    }
    return MCPToolResult.text(buffer.toString().trim());
  }
}

class GridLoadDatasourceTool extends McpLocalTool {
  final AiGridController controller;
  GridLoadDatasourceTool(this.controller);

  @override
  String get name => 'grid_load_datasource';

  @override
  String get description =>
      'Loads a saved dynamic DataGrid datasource by name into the interactive grid.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'name': {
        'type': 'string',
        'description': 'Name of the datasource to load.',
      },
    },
    'required': ['name'],
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final name = arguments['name']?.toString().trim() ?? '';
    if (name.isEmpty) {
      return MCPToolResult.error('Parameter "name" is required.');
    }

    final desc = await AiGridDynamicStorage.getDescriptor(name);
    final model = await AiGridDynamicStorage.getModel(name);
    final rows = await AiGridDynamicStorage.getDataRows(name);

    if (desc == null || model == null || rows == null) {
      return MCPToolResult.error(
        'Datasource "$name" not found in local storage.',
      );
    }

    controller.loadDynamicDatasource(desc, model.toColumns(), rows);

    return MCPToolResult.text(
      'Loaded dynamic datasource "${desc.name}" (${desc.title}) with ${rows.length} rows and ${model.columns.length} columns into the DataGrid.',
    );
  }
}

class GridDeleteDatasourceTool extends McpLocalTool {
  final AiGridController controller;
  GridDeleteDatasourceTool(this.controller);

  @override
  String get name => 'grid_delete_datasource';

  @override
  String get description =>
      'Deletes a dynamic datasource from storage by name.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'name': {
        'type': 'string',
        'description': 'Name of the datasource to delete.',
      },
    },
    'required': ['name'],
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final name = arguments['name']?.toString().trim() ?? '';
    if (name.isEmpty) {
      return MCPToolResult.error('Parameter "name" is required.');
    }

    final success = await AiGridDynamicStorage.deleteDatasource(name);
    if (!success) {
      return MCPToolResult.error('Failed to delete datasource "$name".');
    }
    return MCPToolResult.text(
      'Successfully deleted dynamic datasource "$name".',
    );
  }
}

class GridFetchWebDataTool extends McpLocalTool {
  final AiGridController controller;
  GridFetchWebDataTool(this.controller);

  @override
  String get name => 'grid_fetch_web_data';

  @override
  String get description =>
      'Fetches tabular data from a public HTTP GET endpoint (JSON API or HTML table) and optionally registers it as a read-only dynamic DataGrid.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'url': {
        'type': 'string',
        'description': 'HTTP or HTTPS URL to fetch data from.',
      },
      'name': {
        'type': 'string',
        'description':
            'Optional name for the datasource. If omitted, inferred from URL.',
      },
      'create_datasource': {
        'type': 'boolean',
        'description': 'Whether to immediately register and display as dynamic DataGrid. Defaults to true.',
      },
    },
    'required': ['url'],
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final url = arguments['url']?.toString().trim() ?? '';
    if (url.isEmpty) return MCPToolResult.error('Parameter "url" is required.');

    final createDs = arguments['create_datasource'] as bool? ?? true;
    final customName = arguments['name']?.toString().trim();

    try {
      final result = await WebTableFetcher.fetch(url);

      if (!result.hasTableData) {
        final snippet =
            result.rawContent != null && result.rawContent!.length > 1000
            ? '${result.rawContent!.substring(0, 1000)}...'
            : result.rawContent ?? 'No tabular content found.';
        return MCPToolResult.text(
          'HTTP GET succeeded but could not automatically parse tabular structure. Raw content:\n\n$snippet\n\n'
          'Use grid_create_dynamic_datasource to construct the table after parsing.',
        );
      }

      if (createDs) {
        final uri = Uri.parse(url);
        final baseName =
            customName ??
            (uri.pathSegments.isNotEmpty ? uri.pathSegments.last : uri.host)
                .replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '')
                .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
        final name = (baseName.isEmpty ? 'web_data' : baseName).toLowerCase();
        final modelName = '${name}_mdl.yaml';
        final datasourceName = '$name.json';
        final now = DateTime.now();

        final dynamicModel = AiGridDynamicModel(
          modelName: modelName,
          datasourceName: datasourceName,
          title: 'Web: $url',
          isReadonly: true,
          sourceType: 'web',
          sourceOrigin: url,
          createdAt: now,
          columns: result.columns,
        );

        final descriptor = AiGridDynamicDescriptor(
          name: name,
          modelName: modelName,
          datasourceName: datasourceName,
          title: 'Web: $url',
          sourceType: 'web',
          sourceOrigin: url,
          isReadonly: true,
          createdAt: now,
          updatedAt: now,
          rowCount: result.rows.length,
        );

        await AiGridDynamicStorage.saveDatasource(
          descriptor: descriptor,
          model: dynamicModel,
          rows: result.rows,
        );

        controller.loadDynamicDatasource(
          descriptor,
          dynamicModel.toColumns(),
          result.rows,
        );

        return MCPToolResult.text(
          'Successfully fetched $url and created read-only dynamic DataGrid "$name" with '
          '${result.rows.length} rows and ${result.columns.length} columns. Grid is now active.',
        );
      } else {
        return MCPToolResult.text(
          'Fetched $url: found ${result.rows.length} rows and ${result.columns.length} columns:\n'
          'Columns: ${result.columns.map((c) => "${c.field} (${c.type.name})").join(", ")}',
        );
      }
    } catch (e) {
      return MCPToolResult.error('Failed to fetch from web: $e');
    }
  }
}

class GridExportDatasourceYamlTool extends McpLocalTool {
  final AiGridController controller;
  GridExportDatasourceYamlTool(this.controller);

  @override
  String get name => 'grid_export_datasource_yaml';

  @override
  String get description =>
      'Exports a dynamic datasource package (model and data rows) as a YAML formatted string.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'name': {
        'type': 'string',
        'description': 'Name of the datasource to export. Defaults to the active dynamic datasource.',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final name =
        arguments['name']?.toString().trim() ??
        controller.activeDynamicDatasource?.name ??
        '';

    if (name.isEmpty) {
      return MCPToolResult.error(
        'No active dynamic datasource found. Specify the "name" parameter.',
      );
    }

    final yamlString = await AiGridDynamicStorage.exportBundleYaml(name);
    if (yamlString == null) {
      return MCPToolResult.error(
        'Datasource "$name" not found in local storage.',
      );
    }

    return MCPToolResult.text(yamlString);
  }
}

/// Tool for importing Excel (.xlsx) workbooks, inspecting worksheets, and loading tables.
class GridImportExcelTool extends McpLocalTool {
  final AiGridController controller;
  GridImportExcelTool(this.controller);

  @override
  String get name => 'grid_import_excel';

  @override
  String get description =>
      'Imports an Excel spreadsheet (.xlsx) into the grid, inspects worksheets, and activates the imported tabular dataset. Can inspect available sheets or import a specific sheet.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'base64': {
        'type': 'string',
        'description': 'Base64 encoded bytes of the .xlsx file.',
      },
      'filePath': {
        'type': 'string',
        'description': 'Path to the .xlsx file on disk (desktop environments).',
      },
      'sheetName': {
        'type': 'string',
        'description': 'Optional name of the worksheet to import. If omitted, the first worksheet is imported.',
      },
      'inspectOnly': {
        'type': 'boolean',
        'description': 'If true, returns sheet metadata, column headers, and row counts without activating the dataset.',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    Uint8List? bytes;
    String fileName = 'workbook.xlsx';

    if (arguments['base64'] != null) {
      try {
        bytes = base64Decode(arguments['base64'].toString().trim());
      } catch (e) {
        return MCPToolResult.error('Invalid base64 encoding: $e');
      }
    } else if (arguments['filePath'] != null) {
      final path = arguments['filePath'].toString().trim();
      if (!kIsWeb) {
        final f = io.File(path);
        if (!await f.exists()) {
          return MCPToolResult.error('File not found: $path');
        }
        bytes = await f.readAsBytes();
        fileName = path.split(RegExp(r'[\\/]')).last;
      } else {
        return MCPToolResult.error(
          'Direct filePath is not supported on web. Provide base64 bytes.',
        );
      }
    }

    if (bytes == null || bytes.isEmpty) {
      return MCPToolResult.error(
        'Either "base64" or "filePath" must be provided to import an Excel file.',
      );
    }

    AiGridExcelWorkbook workbook;
    try {
      workbook = AiGridExcelParser.parseBytes(bytes, fileName: fileName);
    } catch (e) {
      return MCPToolResult.error('Failed to parse Excel workbook: $e');
    }

    if (workbook.sheets.isEmpty) {
      return MCPToolResult.error(
        'No readable worksheets found in this Excel workbook.',
      );
    }

    final inspectOnly = arguments['inspectOnly'] as bool? ?? false;
    if (inspectOnly) {
      final sheetSummaries = workbook.sheets
          .map(
            (s) => {
              'name': s.name,
              'rowCount': s.rowCount,
              'columnCount': s.columnCount,
              'headers': s.headers,
              'preview': s.previewRows.take(2).toList(),
            },
          )
          .toList();

      return MCPToolResult(
        content: [
          MCPContent(
            type: 'text',
            text: jsonEncode({
              'fileName': workbook.fileName,
              'sheetCount': workbook.sheets.length,
              'sheets': sheetSummaries,
            }),
          ),
        ],
      );
    }

    final requestedSheet = arguments['sheetName']?.toString().trim();
    AiGridExcelSheet? sheet;
    if (requestedSheet != null && requestedSheet.isNotEmpty) {
      sheet = workbook.getSheet(requestedSheet);
      if (sheet == null) {
        return MCPToolResult.error(
          'Worksheet "$requestedSheet" not found. Available sheets: ${workbook.sheets.map((s) => s.name).join(", ")}',
        );
      }
    } else {
      sheet = workbook.primarySheet!;
    }

    final rawName = fileName
        .replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '')
        .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_')
        .toLowerCase();
    final cleanSheet = sheet.name
        .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_')
        .toLowerCase();
    final dsName = rawName.isEmpty ? 'excel_dataset' : '${rawName}_$cleanSheet';
    final modelName = '${dsName}_mdl.yaml';
    final datasourceName = '$dsName.json';
    final now = DateTime.now();

    final dynamicModel = AiGridDynamicModel(
      modelName: modelName,
      datasourceName: datasourceName,
      title: '${sheet.name} ($fileName)',
      sourceType: 'file',
      sourceOrigin: fileName,
      createdAt: now,
      columns: sheet.columns,
    );

    final descriptor = AiGridDynamicDescriptor(
      name: dsName,
      modelName: modelName,
      datasourceName: datasourceName,
      title: dynamicModel.title,
      sourceType: 'file',
      sourceOrigin: fileName,
      rowCount: sheet.rows.length,
      createdAt: now,
      updatedAt: now,
      isReadonly: false,
    );

    await AiGridDynamicStorage.saveDatasource(
      descriptor: descriptor,
      model: dynamicModel,
      rows: sheet.rows,
    );

    controller.loadDynamicDatasource(
      descriptor,
      sheet.columns.map((c) => c.toAiGridColumn()).toList(),
      sheet.rows,
    );

    return MCPToolResult(
      content: [
        MCPContent(
          type: 'text',
          text: jsonEncode({
            'status': 'success',
            'message':
                'Successfully imported worksheet "${sheet.name}" ($fileName) into AI Grid.',
            'activeDatasource': dsName,
            'sheet': sheet.name,
            'rowCount': sheet.rows.length,
            'columnCount': sheet.columns.length,
            'columns': sheet.columns
                .map((c) => '${c.title} (${c.type.name})')
                .toList(),
            'availableSheets': workbook.sheets.map((s) => s.name).toList(),
          }),
        ),
      ],
    );
  }
}

/// Tool for applying conditional formatting, data bars, and highlights.
class GridSetConditionalFormatTool extends McpLocalTool {
  final AiGridController controller;

  GridSetConditionalFormatTool(this.controller);

  @override
  String get name => 'grid_set_conditional_format';

  @override
  String get description =>
      'Applies conditional formatting to a column or row. Supports data bars ("data_bar"), rule-based highlights ("highlight"), and color scale gradients ("color_scale").';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'field': {
        'type': 'string',
        'description':
            'Column field name to format, or "*" to highlight the full row.',
      },
      'format_type': {
        'type': 'string',
        'enum': ['data_bar', 'highlight', 'color_scale'],
        'description': 'Type of conditional format: "data_bar", "highlight", or "color_scale".',
      },
      'operator': {
        'type': 'string',
        'description': 'Comparison operator for highlights: ">", "<", ">=", "<=", "==", "!=", "between", "contains".',
      },
      'value': {'description': 'Target value for comparison.'},
      'secondary_value': {
        'description': 'Secondary value for "between" operator.',
      },
      'color': {
        'type': 'string',
        'description': 'Hex color code or name (e.g. "#4CAF50", "green", "red", "blue") for bar or highlight.',
      },
      'negative_color': {
        'type': 'string',
        'description': 'Color for negative data bars.',
      },
      'text_color': {
        'type': 'string',
        'description': 'Color for cell text in highlights.',
      },
      'bold': {
        'type': 'boolean',
        'description': 'Whether text should be bold in highlights.',
      },
      'apply_to_row': {
        'type': 'boolean',
        'description':
            'Whether highlight background color applies to the entire row.',
      },
    },
    'required': ['field', 'format_type'],
  };

  Color? _parseColor(String? input) {
    if (input == null || input.isEmpty) return null;
    final lower = input.toLowerCase().trim();
    switch (lower) {
      case 'red':
        return const Color(0xFFE53935);
      case 'green':
        return const Color(0xFF43A047);
      case 'blue':
        return const Color(0xFF1E88E5);
      case 'amber':
      case 'yellow':
        return const Color(0xFFFFB300);
      case 'orange':
        return const Color(0xFFFB8C00);
      case 'purple':
        return const Color(0xFF8E24AA);
      case 'teal':
        return const Color(0xFF00897B);
    }
    final hex = lower.replaceAll('#', '');
    final val = int.tryParse(hex, radix: 16);
    if (val == null) return null;
    return Color(hex.length <= 6 ? (0xFF000000 | val) : val);
  }

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final field = arguments['field']?.toString().trim() ?? '';
    final typeStr =
        arguments['format_type']?.toString().toLowerCase().trim() ??
        'highlight';

    if (field.isEmpty) {
      return MCPToolResult.error('Field parameter is required.');
    }

    final color = _parseColor(arguments['color']?.toString());
    final negColor = _parseColor(arguments['negative_color']?.toString());
    final textColor = _parseColor(arguments['text_color']?.toString());
    final bold = arguments['bold'] == true;
    final applyToRow = arguments['apply_to_row'] == true;

    AiGridConditionalFormat format;
    if (typeStr == 'data_bar') {
      format = AiGridConditionalFormat.dataBar(
        field: field,
        color: color ?? const Color(0xFF1E88E5),
        negativeColor: negColor ?? const Color(0xFFE53935),
      );
    } else if (typeStr == 'color_scale') {
      format = AiGridConditionalFormat.colorScale(
        field: field,
        minColor:
            _parseColor(arguments['min_color']?.toString()) ??
            const Color(0xFFE53935),
        maxColor:
            _parseColor(arguments['max_color']?.toString()) ??
            const Color(0xFF43A047),
      );
    } else {
      final op = arguments['operator']?.toString() ?? '>';
      final targetVal = arguments['value'] ?? 0;
      final secondVal = arguments['secondary_value'];
      format = AiGridConditionalFormat.highlight(
        field: field,
        operator: op,
        targetValue: targetVal,
        secondaryValue: secondVal,
        backgroundColor: color ?? const Color(0x3343A047),
        textColor: textColor,
        fontWeight: bold ? FontWeight.bold : null,
        applyToRow: applyToRow,
      );
    }

    controller.addConditionalFormat(format);
    return MCPToolResult.text(
      'Successfully applied conditional format ($typeStr) to "$field".',
    );
  }
}

/// Tool for clearing conditional formats.
class GridClearConditionalFormatsTool extends McpLocalTool {
  final AiGridController controller;

  GridClearConditionalFormatsTool(this.controller);

  @override
  String get name => 'grid_clear_conditional_formats';

  @override
  String get description => 'Clears active conditional formatting rules.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'field': {
        'type': 'string',
        'description': 'Optional field name to clear rules for. If omitted, clears all rules.',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final field = arguments['field']?.toString().trim();
    if (field != null && field.isNotEmpty) {
      controller.clearConditionalFormats(field);
      return MCPToolResult.text(
        'Cleared conditional formatting for column "$field".',
      );
    } else {
      controller.clearConditionalFormats();
      return MCPToolResult.text('Cleared all conditional formatting.');
    }
  }
}

/// Tool for inspecting the currently selected rectangular cell range and its summary metrics.
class GridGetSelectedRangeTool extends McpLocalTool {
  final AiGridController controller;

  GridGetSelectedRangeTool(this.controller);

  @override
  String get name => 'grid_get_selected_range';

  @override
  String get description =>
      'Retrieves the currently selected rectangular cell range coordinates, dimensions, and computed statistics (count, sum, average, min, max).';

  @override
  Map<String, dynamic> get inputSchema => {'type': 'object', 'properties': {}};

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final range = controller.selectedCellRange;
    if (range == null) {
      return MCPToolResult.text(
        jsonEncode({
          'hasSelection': false,
          'message': 'No cell range is currently selected.',
        }),
      );
    }

    final summary = controller.calculateSelectedRangeSummary();
    return MCPToolResult.text(
      jsonEncode({
        'hasSelection': true,
        'anchorRow': range.anchorRow,
        'anchorColumn': range.anchorColumnId,
        'extentRow': range.extentRow,
        'extentColumn': range.extentColumnId,
        'firstRow': range.firstRow,
        'lastRow': range.lastRow,
        'isSingleCell': range.isSingleCell,
        'summary': summary?.toJson(),
      }),
    );
  }
}

/// Tool for programmatically selecting a rectangular cell range.
class GridSelectRangeTool extends McpLocalTool {
  final AiGridController controller;

  GridSelectRangeTool(this.controller);

  @override
  String get name => 'grid_select_range';

  @override
  String get description =>
      'Selects an interactive rectangular range of cells on the DataGrid canvas. Can select by explicit coordinates (startRow, startColumn, endRow, endColumn) OR semantically by column condition (field, condition: "lowest"|"highest"|"lessThan"|"greaterThan"|"negative"|"equals"|"contains"|"all", targetValue, count). Selected cells are highlighted with real-time stats (Sum, Avg, Min, Max, Count) in the status bar. NOTE: ALWAYS use this tool (NOT grid_set_filter) whenever the user asks to "select", "highlight", or "focus" cells!';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'field': {
        'type': 'string',
        'description': 'Target column field name or title to evaluate (e.g. "urgency", "margin", "profit", "sales").',
      },
      'condition': {
        'type': 'string',
        'description': 'Selection criterion: "lowest", "highest", "lessThan", "greaterThan", "negative", "equals", "contains", or "all".',
      },
      'targetValue': {
        'description': 'Target threshold or category value for criteria (can be a number like 0.20 or a string like "Critical", "P1", "Positive").',
      },
      'entireRow': {
        'type': 'boolean',
        'description': 'Whether to select all columns across the matching rows rather than just the target column.',
      },
      'count': {
        'type': 'integer',
        'description': 'Optional number of cells/rows to select (e.g. 3, 5). Defaults to 3 or matching count.',
      },
      'startRow': {
        'type': 'integer',
        'description': '0-indexed starting row index for coordinate selection.',
      },
      'startColumn': {
        'type': 'string',
        'description': 'Starting column field name for coordinate selection.',
      },
      'endRow': {
        'type': 'integer',
        'description': '0-indexed ending row index for coordinate selection.',
      },
      'endColumn': {
        'type': 'string',
        'description': 'Ending column field name for coordinate selection.',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    // 1. Direct coordinate mode:
    final rawStartRow = arguments['startRow'];
    final startRow = (rawStartRow is num)
        ? rawStartRow.toInt()
        : int.tryParse(rawStartRow?.toString() ?? '');
    final startColumn = arguments['startColumn']?.toString().trim();
    final rawEndRow = arguments['endRow'];
    final endRow = (rawEndRow is num)
        ? rawEndRow.toInt()
        : int.tryParse(rawEndRow?.toString() ?? '');
    final endColumn = arguments['endColumn']?.toString().trim();

    if (startRow != null &&
        startColumn != null &&
        endRow != null &&
        endColumn != null) {
      controller.selectCellRange(
        anchorRow: startRow,
        anchorColumn: startColumn,
        extentRow: endRow,
        extentColumn: endColumn,
      );

      final summary = controller.calculateSelectedRangeSummary();
      return MCPToolResult.text(
        jsonEncode({
          'status': 'selected',
          'mode': 'coordinates',
          'anchorRow': startRow,
          'anchorColumn': startColumn,
          'extentRow': endRow,
          'extentColumn': endColumn,
          'summary': summary?.toJson(),
          'message':
              'Selected cells from ($startRow, $startColumn) to ($endRow, $endColumn).',
        }),
      );
    }

    // 2. Semantic query mode (e.g. "select all Critical urgency tickets" or "select low margin cells"):
    final field = arguments['field']?.toString().trim();
    final condition =
        (arguments['condition']?.toString().trim().toLowerCase()) ?? 'lowest';
    final rawTarget = arguments['targetValue'];
    final num? targetNum = (rawTarget is num)
        ? rawTarget
        : num.tryParse(
            rawTarget?.toString().replaceAll(RegExp(r'[^0-9.-]'), '') ?? '',
          );
    final String? targetString = (rawTarget != null)
        ? rawTarget.toString().trim()
        : null;
    final rawCount = arguments['count'];
    final count = (rawCount is num)
        ? rawCount.toInt()
        : int.tryParse(rawCount?.toString() ?? '');
    final bool entireRow =
        arguments['entireRow'] == true ||
        arguments['entireRow']?.toString().toLowerCase() == 'true' ||
        arguments['allColumns'] == true;

    // Match column
    AiGridColumn? targetCol;
    if (field != null && field.isNotEmpty) {
      final fLower = field.toLowerCase();
      for (final col in controller.columns) {
        if (col.field.toLowerCase() == fLower ||
            col.title.toLowerCase() == fLower) {
          targetCol = col;
          break;
        }
      }
    }
    targetCol ??=
        controller.columns
            .where(
              (c) =>
                  c.type == AiGridColumnType.number ||
                  c.type == AiGridColumnType.currency,
            )
            .firstOrNull ??
        (controller.columns.isNotEmpty ? controller.columns.first : null);

    if (targetCol == null || controller.rows.isEmpty) {
      return MCPToolResult.error(
        'No rows or valid column found to select cells.',
      );
    }

    final totalRows = controller.rows.length;
    if (condition == 'all' && (targetString == null || targetString.isEmpty)) {
      final firstCol = controller.columns.first.field;
      final lastCol = controller.columns.last.field;
      controller.selectCellRange(
        anchorRow: 0,
        anchorColumn: firstCol,
        extentRow: totalRows - 1,
        extentColumn: lastCol,
      );
      final summary = controller.calculateSelectedRangeSummary();
      return MCPToolResult.text(
        jsonEncode({
          'status': 'selected',
          'mode': 'all',
          'rowCount': totalRows,
          'summary': summary?.toJson(),
          'message': 'Selected all cells across $totalRows rows.',
        }),
      );
    }

    // 2a. Text / Categorical matching (e.g. "Critical", "P1 (Critical)", "Positive", "Refund"):
    final bool isTextCondition =
        targetString != null &&
        targetString.isNotEmpty &&
        (targetNum == null || condition == 'equals' || condition == 'contains');

    if (isTextCondition) {
      final targetLower = targetString.toLowerCase();
      int matching = 0;
      for (final row in controller.rows) {
        final val = row[targetCol.field]?.toString().toLowerCase() ?? '';
        if (val.contains(targetLower)) matching++;
      }

      // Sort grid so matching items cluster contiguously at top
      controller.setSorting(targetCol.field, descending: false);

      final selectCount = count != null
          ? count.clamp(1, totalRows)
          : (matching > 0 ? matching : 1);
      final extentRow = (selectCount - 1).clamp(0, totalRows - 1);

      final startCol = (startColumn != null && startColumn.isNotEmpty)
          ? startColumn
          : (entireRow ? controller.columns.first.field : targetCol.field);
      final endCol = (endColumn != null && endColumn.isNotEmpty)
          ? endColumn
          : (entireRow ? controller.columns.last.field : targetCol.field);

      controller.selectCellRange(
        anchorRow: 0,
        anchorColumn: startCol,
        extentRow: extentRow,
        extentColumn: endCol,
      );

      final summary = controller.calculateSelectedRangeSummary();
      return MCPToolResult.text(
        jsonEncode({
          'status': 'selected',
          'mode': 'categorical',
          'field': targetCol.field,
          'columnTitle': targetCol.title,
          'targetValue': targetString,
          'selectedCount': extentRow + 1,
          'summary': summary?.toJson(),
          'message':
              'Selected ${extentRow + 1} rows matching "$targetString" in "${targetCol.title}".',
        }),
      );
    }

    // 2b. Numeric condition matching (e.g. "lowest", "highest", "lessThan", "greaterThan"):
    final bool isDescending =
        (condition == 'highest' ||
        condition == 'greaterthan' ||
        condition == 'top');

    // Sort grid so matching cells cluster contiguously at top (rows 0..N)
    controller.setSorting(targetCol.field, descending: isDescending);

    // Determine selection row count
    int selectCount = count ?? 3;
    if (targetNum != null) {
      final targetValue = targetNum.toDouble();
      int matching = 0;
      for (final row in controller.rows) {
        final val = row[targetCol.field];
        final num? nVal = (val is num)
            ? val
            : num.tryParse(
                val?.toString().replaceAll(RegExp(r'[^0-9.-]'), '') ?? '',
              );
        if (nVal != null) {
          if (condition == 'lessthan' && nVal < targetValue) matching++;
          if (condition == 'greaterthan' && nVal > targetValue) matching++;
          if (condition == 'negative' && nVal < 0) matching++;
        }
      }
      if (matching > 0) {
        selectCount = count != null ? count.clamp(1, matching) : matching;
      }
    } else if (condition == 'negative') {
      int matching = 0;
      for (final row in controller.rows) {
        final val = row[targetCol.field];
        final num? nVal = (val is num)
            ? val
            : num.tryParse(
                val?.toString().replaceAll(RegExp(r'[^0-9.-]'), '') ?? '',
              );
        if (nVal != null && nVal < 0) matching++;
      }
      if (matching > 0) {
        selectCount = count != null ? count.clamp(1, matching) : matching;
      }
    }

    final int extentRow = selectCount.clamp(1, totalRows).toInt() - 1;
    final startCol = (startColumn != null && startColumn.isNotEmpty)
        ? startColumn
        : (entireRow ? controller.columns.first.field : targetCol.field);
    final endCol = (endColumn != null && endColumn.isNotEmpty)
        ? endColumn
        : (entireRow ? controller.columns.last.field : targetCol.field);

    controller.selectCellRange(
      anchorRow: 0,
      anchorColumn: startCol,
      extentRow: extentRow,
      extentColumn: endCol,
    );

    final summary = controller.calculateSelectedRangeSummary();
    return MCPToolResult.text(
      jsonEncode({
        'status': 'selected',
        'mode': 'semantic',
        'field': targetCol.field,
        'columnTitle': targetCol.title,
        'condition': condition,
        'selectedCellsCount': (extentRow + 1),
        'summary': summary?.toJson(),
        'message':
            'Selected ${extentRow + 1} ${isDescending ? "highest" : "lowest"} cells in "${targetCol.title}". Selection stats: Count: ${summary?.cellCount}, Sum: ${summary?.sum}, Avg: ${summary?.average}, Min: ${summary?.min}, Max: ${summary?.max}.',
      }),
    );
  }
}

/// Tool allowing AI or users to dynamically create an AI-synthesized smart column.
class GridAddSmartColumnTool extends McpLocalTool {
  final AiGridController controller;
  GridAddSmartColumnTool(this.controller);

  @override
  String get name => 'grid_add_smart_column';

  @override
  String get description =>
      'Adds a new AI-synthesized smart column to the DataGrid. Values are evaluated automatically by an LLM prompt template based on row context (e.g. sentiment classification, urgency scoring, translation, summarization, or categorization).';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'required': ['field', 'title', 'promptTemplate'],
    'properties': {
      'field': {
        'type': 'string',
        'description': 'Unique identifier for the new smart column (e.g. "sentiment", "urgency").',
      },
      'title': {
        'type': 'string',
        'description': 'Display header title for the column (e.g. "AI Sentiment", "Urgency").',
      },
      'promptTemplate': {
        'type': 'string',
        'description': 'Prompt template with {fieldName} interpolation placeholders (e.g. "Classify sentiment of \'{feedback}\' into Positive, Neutral, or Negative").',
      },
      'options': {
        'type': 'array',
        'items': {'type': 'string'},
        'description': 'Optional list of discrete allowed option values (e.g. ["Positive", "Neutral", "Negative"]).',
      },
      'autoRun': {
        'type': 'boolean',
        'description': 'Whether to immediately trigger LLM evaluation across all rows (default: true).',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final field = arguments['field']?.toString().trim();
    final title = arguments['title']?.toString().trim();
    final promptTemplate = arguments['promptTemplate']?.toString().trim();
    final autoRun = arguments['autoRun'] as bool? ?? true;

    if (field == null ||
        field.isEmpty ||
        title == null ||
        title.isEmpty ||
        promptTemplate == null ||
        promptTemplate.isEmpty) {
      return MCPToolResult.error(
        'Parameters "field", "title", and "promptTemplate" are required.',
      );
    }

    List<String>? options;
    if (arguments['options'] is List) {
      options = (arguments['options'] as List)
          .map((e) => e.toString())
          .toList();
    }

    final smartCol = AiGridSmartColumn(
      field: field,
      title: title,
      promptTemplate: promptTemplate,
      options: options,
      autoExecute: autoRun,
    );

    controller.addSmartColumn(smartCol, autoRun: autoRun);

    return MCPToolResult.text(
      jsonEncode({
        'status': 'added',
        'field': field,
        'title': title,
        'promptTemplate': promptTemplate,
        'options': options,
        'autoRun': autoRun,
        'message':
            'Successfully added AI Smart Column "$title" ($field). Evaluation initiated.',
      }),
    );
  }
}

/// Tool executing prompt evaluation for AI smart columns across all rows.
class GridRunSmartColumnsTool extends McpLocalTool {
  final AiGridController controller;
  GridRunSmartColumnsTool(this.controller);

  @override
  String get name => 'grid_run_smart_columns';

  @override
  String get description =>
      'Executes prompt evaluation for all or a specific AI smart column across all rows in the DataGrid.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'field': {
        'type': 'string',
        'description': 'Optional field name to run. If omitted, all smart columns are evaluated.',
      },
      'force': {
        'type': 'boolean',
        'description': 'Whether to re-evaluate cells that already have generated values (default: false).',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final field = arguments['field']?.toString().trim();
    final force = arguments['force'] as bool? ?? false;

    if (controller.smartColumns.isEmpty) {
      return MCPToolResult.error(
        'No AI Smart Columns found in the current DataGrid.',
      );
    }

    await controller.runSmartColumns(field: field, force: force);

    return MCPToolResult.text(
      jsonEncode({
        'status': 'completed',
        'targetField': field ?? 'all',
        'force': force,
        'smartColumnsCount': controller.smartColumns.length,
        'message': 'Completed AI smart column evaluation across all rows.',
      }),
    );
  }
}

/// Tool for expanding, collapsing, or toggling master-detail child row panels.
class GridToggleRowDetailTool extends McpLocalTool {
  final AiGridController controller;
  GridToggleRowDetailTool(this.controller);

  @override
  String get name => 'grid_toggle_row_detail';

  @override
  String get description =>
      'Expands, collapses, or toggles the master-detail child panel for a specific row by its row index or key (e.g. order ID).';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'rowIndex': {
        'type': 'integer',
        'description':
            '0-based row index in the active grid view to expand/collapse.',
      },
      'rowKey': {
        'type': 'string',
        'description':
            'Unique row key or ID (e.g. "CA-2016-152156") of the record.',
      },
      'expand': {
        'type': 'boolean',
        'description': 'Optional explicit target state. If true, expands; if false, collapses; if omitted, toggles.',
      },
    },
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    if (!controller.isMasterDetailEnabled) {
      return MCPToolResult.error(
        'Master-detail child rows are not enabled on this DataGrid.',
      );
    }

    final rowIndex = arguments['rowIndex'] as int?;
    final rowKey = arguments['rowKey'];
    final explicitExpand = arguments['expand'] as bool?;

    Object? targetKey;
    if (rowKey != null) {
      targetKey = rowKey;
    } else if (rowIndex != null) {
      final rows = controller.fitController?.data.view ?? [];
      if (rowIndex < 0 || rowIndex >= rows.length) {
        return MCPToolResult.error(
          'Row index $rowIndex is out of range (0 to ${rows.length - 1}).',
        );
      }
      targetKey = controller.resolveRowKey(rows[rowIndex]);
    } else {
      return MCPToolResult.error(
        'Either "rowIndex" or "rowKey" must be provided.',
      );
    }

    if (targetKey == null) {
      return MCPToolResult.error('Target row key could not be resolved.');
    }

    final effectiveKey = targetKey;
    final wasExpanded = controller.isRowExpanded(effectiveKey);
    if (explicitExpand == true) {
      controller.expandRow(effectiveKey);
    } else if (explicitExpand == false) {
      controller.collapseRow(effectiveKey);
    } else {
      controller.toggleRowDetail(effectiveKey);
    }

    final isNowExpanded = controller.isRowExpanded(effectiveKey);

    return MCPToolResult.text(
      jsonEncode({
        'targetKey': targetKey.toString(),
        'wasExpanded': wasExpanded,
        'isNowExpanded': isNowExpanded,
        'totalExpanded': controller.expandedDetailCount,
        'message':
            'Row "$targetKey" detail panel is now ${isNowExpanded ? "expanded" : "collapsed"}.',
      }),
    );
  }
}

/// Tool for expanding all master-detail child panels across visible rows.
class GridExpandAllDetailsTool extends McpLocalTool {
  final AiGridController controller;
  GridExpandAllDetailsTool(this.controller);

  @override
  String get name => 'grid_expand_all_details';

  @override
  String get description =>
      'Expands all master-detail child panels across visible rows in the grid (unless accordion mode is enabled).';

  @override
  Map<String, dynamic> get inputSchema => {'type': 'object', 'properties': {}};

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    if (!controller.isMasterDetailEnabled) {
      return MCPToolResult.error(
        'Master-detail child rows are not enabled on this DataGrid.',
      );
    }
    if (controller.masterDetailOptions?.autoCollapseOthers == true) {
      return MCPToolResult.error(
        'Cannot expand all rows because accordion mode (autoCollapseOthers) is active.',
      );
    }

    controller.expandAllDetails();

    return MCPToolResult.text(
      jsonEncode({
        'status': 'expanded_all',
        'totalExpanded': controller.expandedDetailCount,
        'message':
            'Successfully expanded ${controller.expandedDetailCount} row detail panels.',
      }),
    );
  }
}

/// Tool for collapsing all open master-detail child panels.
class GridCollapseAllDetailsTool extends McpLocalTool {
  final AiGridController controller;
  GridCollapseAllDetailsTool(this.controller);

  @override
  String get name => 'grid_collapse_all_details';

  @override
  String get description =>
      'Collapses all currently open master-detail child panels in the DataGrid.';

  @override
  Map<String, dynamic> get inputSchema => {'type': 'object', 'properties': {}};

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    if (!controller.isMasterDetailEnabled) {
      return MCPToolResult.error(
        'Master-detail child rows are not enabled on this DataGrid.',
      );
    }

    final prevCount = controller.expandedDetailCount;
    controller.collapseAllDetails();

    return MCPToolResult.text(
      jsonEncode({
        'status': 'collapsed_all',
        'previouslyExpanded': prevCount,
        'totalExpanded': 0,
        'message': 'Successfully collapsed all ($prevCount) row detail panels.',
      }),
    );
  }
}

/// Tool returning the master-detail configuration and list of expanded rows.
class GridGetDetailStatusTool extends McpLocalTool {
  final AiGridController controller;
  GridGetDetailStatusTool(this.controller);

  @override
  String get name => 'grid_get_detail_status';

  @override
  String get description =>
      'Returns the current master-detail configuration, whether child rows are enabled, and the list of currently expanded row keys.';

  @override
  Map<String, dynamic> get inputSchema => {'type': 'object', 'properties': {}};

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final isEnabled = controller.isMasterDetailEnabled;
    final opts = controller.masterDetailOptions;
    final expanded = controller.expandedDetailKeys
        .map((k) => k.toString())
        .toList();

    return MCPToolResult.text(
      jsonEncode({
        'enabled': isEnabled,
        'autoCollapseOthers': opts?.autoCollapseOthers ?? false,
        'detailRowHeight': opts?.detailRowHeight ?? 240.0,
        'expandedCount': expanded.length,
        'expandedKeys': expanded,
      }),
    );
  }
}

/// Tool performing comprehensive data quality auditing on the active dataset.
class GridAuditDataTool extends McpLocalTool {
  final AiGridController controller;
  GridAuditDataTool(this.controller);

  @override
  String get name => 'grid_audit_data';

  @override
  String get description =>
      'Performs an automated data quality audit across all grid rows and columns, detecting duplicates, missing values, dirty numbers, mixed date formats, inconsistent whitespace, and statistical outliers. Returns an overall health score (0-100) and actionable remediation proposals.';

  @override
  Map<String, dynamic> get inputSchema => {'type': 'object', 'properties': {}};

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final report = controller.auditData();
    return MCPToolResult.text(jsonEncode(report.toJson()));
  }
}

/// Tool applying automated data cleaning transformations to resolve detected anomalies.
class GridApplyDataCleanseTool extends McpLocalTool {
  final AiGridController controller;
  GridApplyDataCleanseTool(this.controller);

  @override
  String get name => 'grid_apply_data_cleanse';

  @override
  String get description =>
      'Applies automated data cleaning transformations to resolve detected quality anomalies (e.g. clean_all, remove_duplicates, clean_numbers, standardize_dates, trim_whitespace, impute_missing, cap_outliers).';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'action': {
        'type': 'string',
        'enum': [
          'clean_all',
          'remove_duplicates',
          'clean_numbers',
          'standardize_dates',
          'trim_whitespace',
          'impute_missing',
          'cap_outliers',
        ],
        'description': 'The data cleansing action to execute.',
      },
      'field': {
        'type': 'string',
        'description': 'Target column field name for column-specific actions.',
      },
      'impute_strategy': {
        'type': 'string',
        'enum': ['median', 'mean', 'mode', 'zero', 'empty', 'constant'],
        'description': 'Imputation strategy when action is impute_missing.',
      },
      'constant_value': {
        'description': 'Value to fill when impute_strategy is constant.',
      },
    },
    'required': ['action'],
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final rawAction =
        arguments['action']?.toString().toLowerCase().trim() ?? '';
    final field = arguments['field']?.toString().trim();

    if (rawAction == 'clean_all') {
      final res = controller.cleanAllData();
      return MCPToolResult.text(jsonEncode(res.toJson()));
    }

    AiGridCleanseAction action;
    switch (rawAction) {
      case 'remove_duplicates':
        action = AiGridCleanseAction.removeDuplicates;
        break;
      case 'clean_numbers':
        action = AiGridCleanseAction.cleanNumbers;
        break;
      case 'standardize_dates':
        action = AiGridCleanseAction.standardizeDates;
        break;
      case 'trim_whitespace':
        action = AiGridCleanseAction.trimWhitespace;
        break;
      case 'impute_missing':
        action = AiGridCleanseAction.imputeMissing;
        break;
      case 'cap_outliers':
        action = AiGridCleanseAction.capOutliers;
        break;
      default:
        return MCPToolResult.error('Unrecognized action "$rawAction".');
    }

    AiGridImputeStrategy? imputeStrategy;
    if (arguments['impute_strategy'] != null) {
      final stratStr = arguments['impute_strategy']
          .toString()
          .toLowerCase()
          .trim();
      for (final s in AiGridImputeStrategy.values) {
        if (s.name.toLowerCase() == stratStr) {
          imputeStrategy = s;
          break;
        }
      }
    }

    final remediation = AiGridAuditRemediation(
      action: action,
      label: 'Execute $rawAction',
      description: 'Applied $rawAction cleanse',
      field: field,
      imputeStrategy: imputeStrategy,
      constantValue: arguments['constant_value'],
    );

    final res = controller.cleanData(remediation);
    return MCPToolResult.text(jsonEncode(res.toJson()));
  }
}

/// MCP tool to switch layout view mode between standard DataGrid and mobile Card feed.
class GridSetViewModeTool extends McpLocalTool {
  final AiGridController controller;

  GridSetViewModeTool(this.controller);

  @override
  String get name => 'grid_set_view_mode';

  @override
  String get description =>
      'Switches the grid layout presentation mode between standard DataGrid ("grid") and mobile-responsive Card feed ("card").';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'mode': {
        'type': 'string',
        'enum': ['grid', 'card'],
        'description': 'Target view mode ("grid" or "card").',
      },
    },
    'required': ['mode'],
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final modeStr = arguments['mode']?.toString().toLowerCase().trim();
    if (modeStr == 'card') {
      controller.setViewMode(AiGridViewMode.card);
      return MCPToolResult.text('Switched view mode to mobile Card feed.');
    } else if (modeStr == 'grid') {
      controller.setViewMode(AiGridViewMode.grid);
      return MCPToolResult.text('Switched view mode to DataGrid table.');
    }
    return MCPToolResult.error(
      'Invalid view mode "$modeStr". Expected "grid" or "card".',
    );
  }
}

/// MCP tool to trigger contextual row/cell actions (AI summary, message draft, outlier explanation, filtering).
class GridExecuteContextActionTool extends McpLocalTool {
  final AiGridController controller;

  GridExecuteContextActionTool(this.controller);

  @override
  String get name => 'grid_execute_context_action';

  @override
  String get description =>
      'Triggers a contextual AI or data action for a specific row/cell, such as asking AI about the record, drafting an email/message, explaining an outlier value, or filtering similar records.';

  @override
  Map<String, dynamic> get inputSchema => {
    'type': 'object',
    'properties': {
      'action': {
        'type': 'string',
        'enum': [
          'ask_ai',
          'draft_message',
          'explain_value',
          'filter_similar',
          'copy_cell',
          'copy_row',
          'custom',
        ],
        'description': 'Action to perform.',
      },
      'row_index': {
        'type': 'integer',
        'description':
            'Zero-based index of the target row in the active dataset.',
      },
      'field': {
        'type': 'string',
        'description': 'Target column field (required for explain_value, filter_similar, copy_cell).',
      },
      'custom_action_id': {
        'type': 'string',
        'description': 'Custom action ID when action is "custom".',
      },
    },
    'required': ['action', 'row_index'],
  };

  @override
  Future<MCPToolResult> execute(Map<String, dynamic> arguments) async {
    final action = arguments['action']?.toString().toLowerCase().trim();
    final rowIndex = arguments['row_index'] as int?;
    final field = arguments['field']?.toString();

    if (rowIndex == null ||
        rowIndex < 0 ||
        rowIndex >= controller.rows.length) {
      return MCPToolResult.error(
        'Invalid row_index: $rowIndex. Active row count is ${controller.rows.length}.',
      );
    }

    final row = controller.rows[rowIndex];

    switch (action) {
      case 'ask_ai':
        controller.askAiAboutRow(row);
        return MCPToolResult.text(
          'Seeded AI prompt inquiring about record #$rowIndex into assistant.',
        );

      case 'draft_message':
        controller.draftMessageFromRow(row);
        return MCPToolResult.text(
          'Seeded AI prompt drafting a communication from record #$rowIndex into assistant.',
        );

      case 'explain_value':
        if (field == null || field.isEmpty) {
          return MCPToolResult.error(
            'Action "explain_value" requires a "field" argument.',
          );
        }
        controller.explainCellValue(row, field);
        return MCPToolResult.text(
          'Seeded AI prompt explaining field "$field" for record #$rowIndex into assistant.',
        );

      case 'filter_similar':
        if (field == null || field.isEmpty) {
          return MCPToolResult.error(
            'Action "filter_similar" requires a "field" argument.',
          );
        }
        final val = row[field];
        controller.filterSimilar(field: field, value: val);
        return MCPToolResult.text('Applied filter on "$field" equals "$val".');

      case 'copy_cell':
        if (field == null || field.isEmpty) {
          return MCPToolResult.error(
            'Action "copy_cell" requires a "field" argument.',
          );
        }
        final val = row[field]?.toString() ?? '';
        return MCPToolResult.text('Cell value: $val');

      case 'copy_row':
        return MCPToolResult.text(jsonEncode(row));

      case 'custom':
        final customId = arguments['custom_action_id']?.toString();
        final customAction = controller.contextMenuConfig.customActions
            .where((a) => a.id == customId)
            .firstOrNull;
        if (customAction == null) {
          return MCPToolResult.error(
            'Custom action with id "$customId" not found.',
          );
        }
        // Note: custom actions requiring BuildContext are invoked headless here if supported
        return MCPToolResult.text('Custom action "$customId" located.');

      default:
        return MCPToolResult.error('Unrecognized action: $action');
    }
  }
}
