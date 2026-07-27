/// 单词数据解析器 — 将 DictEntry 的原始字段解析为结构化数据
///
/// ECDICT 的数据是扁平文本格式，通过解析将其转化为可供 UI 直接使用的结构化对象。
class WordDataParser {
  // ============================================================
  // 英文释义解析
  // ============================================================

  /// 解析 definition 字段为多条英文释义
  ///
  /// 输入："n. any standardized procedure for testing\nn. the act of undergoing testing\nv. to test"
  /// 输出：[DefinitionEntry(pos: "n.", text: "any standardized procedure..."), ...]
  static List<DefinitionEntry> parseDefinitions(String? definition) {
    if (definition == null || definition.trim().isEmpty) return [];

    final entries = <DefinitionEntry>[];
    final lines = definition.split('\n');

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      final parsed = _parseDefinitionLine(trimmed);
      if (parsed != null) {
        entries.add(parsed);
      }
    }

    return entries;
  }

  static DefinitionEntry? _parseDefinitionLine(String line) {
    // 匹配词性前缀：n. / v. / adj. / adv. / prep. / conj. / pron. / art. / int. / a. / s. / vi. / vt.
    final posPatterns = [
      'n.',  'v.',  'adj.', 'adv.', 'prep.', 'conj.', 'pron.',
      'art.', 'int.', 'a.',  's.',  'vi.',  'vt.',   'abbr.',
    ];

    for (final pos in posPatterns) {
      if (line.startsWith('$pos ')) {
        final text = line.substring(pos.length).trim();
        if (text.isNotEmpty) {
          return DefinitionEntry(pos: pos, text: text);
        }
      }
    }

    // 没有匹配到词性前缀，作为无标签释义
    return DefinitionEntry(pos: null, text: line);
  }

  // ============================================================
  // 中文翻译解析
  // ============================================================

  /// 解析 translation 字段为按词性分组的中文翻译
  ///
  /// 输入："n. 测试, 试验\nvt. 测试\nvi. 接受测验\n[计] 计算机"
  /// 输出：[TranslationGroup(pos: "n.", items: ["测试", "试验"]), ...]
  static List<TranslationGroup> parseTranslations(String? translation) {
    if (translation == null || translation.trim().isEmpty) return [];

    final groups = <String, TranslationGroup>{}; // key = "$pos|$domain"
    final lines = translation.split('\n');
    String? currentPos;
    String? currentDomain;

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      // 检测领域标记 [xx]
      final domainMatch = RegExp(r'^\[(.+?)\]\s*(.*)').firstMatch(trimmed);
      if (domainMatch != null) {
        currentDomain = domainMatch.group(1)!;
        final rest = domainMatch.group(2) ?? '';
        if (rest.isNotEmpty) {
          final key = _makeGroupKey(currentPos, currentDomain);
          groups.putIfAbsent(
            key,
            () => TranslationGroup(
              pos: currentPos,
              domain: currentDomain,
              items: [],
            ),
          );
          groups[key]!.items.add(rest);
        }
        continue;
      }

      // 检测词性标记
      final posParsed = _parsePosAndText(trimmed);
      if (posParsed != null) {
        currentPos = posParsed.pos;
        currentDomain = posParsed.domain;
        if (posParsed.text.isNotEmpty) {
          final key = _makeGroupKey(currentPos, currentDomain);
          groups.putIfAbsent(
            key,
            () => TranslationGroup(
              pos: currentPos,
              domain: currentDomain,
              items: [],
            ),
          );
          groups[key]!.items.add(posParsed.text);
        }
        continue;
      }

      // 没有词性/领域标记，追加到上一组
      if (groups.isNotEmpty && trimmed.isNotEmpty) {
        groups.values.last.items.add(trimmed);
      }
    }

    return groups.values.toList();
  }

  /// 解析 "n. 测试, 试验" 或 "vt. 测试" 或 "a. 美丽的"
  /// 返回 (pos, text)
  static ({String pos, String? domain, String text})? _parsePosAndText(String line) {
    final posPatterns = [
      'n.',  'v.',  'adj.', 'adv.', 'prep.', 'conj.', 'pron.',
      'art.', 'int.', 'a.',  's.',  'vi.',  'vt.',   'abbr.',
    ];

    for (final pos in posPatterns) {
      if (line.startsWith('$pos ')) {
        var text = line.substring(pos.length).trim();

        // 检测领域标记 [xx] 在文本中
        String? domain;
        final domainInText = RegExp(r'^\[(.+?)\]\s*(.*)').firstMatch(text);
        if (domainInText != null) {
          domain = domainInText.group(1)!;
          text = domainInText.group(2) ?? '';
        }

        return (pos: pos, domain: domain, text: text);
      }
    }

    return null;
  }

  // ============================================================
  // 词形变化解析
  // ============================================================

  /// 从 exchange 字段解析结构化词形变化
  ///
  /// 输入："s:tests/d:tested/i:testing/p:tested/3:tests"
  /// 输出：ExchangeData(pastTense: "tested", pastParticiple: "tested", ...)
  static ExchangeData? parseExchange(String? exchange) {
    if (exchange == null || exchange.trim().isEmpty) return null;

    final data = <String, String>{};
    final parts = exchange.split('/');

    for (final part in parts) {
      final colon = part.indexOf(':');
      if (colon > 0 && colon < part.length - 1) {
        final key = part.substring(0, colon);
        final value = part.substring(colon + 1);
        if (!data.containsKey(key)) {
          data[key] = value;
        }
      }
    }

    if (data.isEmpty) return null;

    return ExchangeData(
      pastTense: data['p'],
      pastParticiple: data['d'],
      presentParticiple: data['i'],
      plural: data['s'],
      thirdPerson: data['3'],
      comparative: data['r'],
      superlative: data['t'],
      baseForm: data['0'],
      variant: data['1'],
    );
  }

  /// 生成分组 key（跨函数调用避免 flow analysis 误判）
  static String _makeGroupKey(String? pos, String? domain) {
    return '${pos ?? ''}|${domain ?? ''}';
  }

  /// 从 ExchangeData 获取有标签的列表（用于 UI 展示）
  static List<({String label, String value})> getExchangeList(ExchangeData data) {
    final list = <({String label, String value})>[];
    if (data.pastTense != null) list.add((label: '过去式', value: data.pastTense!));
    if (data.pastParticiple != null) list.add((label: '过去分词', value: data.pastParticiple!));
    if (data.presentParticiple != null) list.add((label: '现在分词', value: data.presentParticiple!));
    if (data.plural != null) list.add((label: '复数', value: data.plural!));
    if (data.thirdPerson != null) list.add((label: '三单', value: data.thirdPerson!));
    if (data.comparative != null) list.add((label: '比较级', value: data.comparative!));
    if (data.superlative != null) list.add((label: '最高级', value: data.superlative!));
    return list;
  }

  // ============================================================
  // 同根词/词族推导
  // ============================================================

  /// 从 exchange 字段推导同根词列表（含原词本身）
  ///
  /// exchange "p:ran/i:running/d:run/3:runs"
  /// → ["run", "ran", "running", "runs"]
  static List<String> deriveWordFamily(String word, String? exchange) {
    final family = <String>{word};

    if (exchange != null && exchange.isNotEmpty) {
      final parts = exchange.split('/');
      for (final part in parts) {
        final colon = part.indexOf(':');
        if (colon > 0 && colon < part.length - 1) {
          final value = part.substring(colon + 1);
          family.add(value);
        }
      }
    }

    // 排序：原词在前，其他按字母序
    final list = family.toList();
    list.sort((a, b) {
      if (a == word) return -1;
      if (b == word) return 1;
      return a.compareTo(b);
    });

    return list;
  }

  // ============================================================
  // 词性频率解析
  // ============================================================

  /// 解析 pos 字段为词性频率列表
  ///
  /// 输入："n:64/v:36"
  /// 输出：[PosEntry(pos: "n", label: "名词", frequency: 64), ...]
  static List<PosEntry> parsePosList(String? pos) {
    if (pos == null || pos.trim().isEmpty) return [];

    final entries = <PosEntry>[];
    final parts = pos.split('/');

    for (final part in parts) {
      final colon = part.indexOf(':');
      if (colon > 0 && colon < part.length - 1) {
        final code = part.substring(0, colon);
        final freq = int.tryParse(part.substring(colon + 1));
        entries.add(PosEntry(
          pos: code,
          label: _posLabel(code),
          frequency: freq,
        ));
      }
    }

    return entries;
  }

  static String _posLabel(String code) {
    const map = {
      'n': '名词',  'v': '动词',  'adj': '形容词', 'adv': '副词',
      'prep': '介词', 'conj': '连词', 'pron': '代词', 'art': '冠词',
      'int': '感叹词', 'a': '形容词', 's': '形容词', 'vi': '不及物动词',
      'vt': '及物动词', 'j': '形容词',
    };
    return map[code] ?? code;
  }
}

// ============================================================
// 数据模型
// ============================================================

/// 一条英文释义
class DefinitionEntry {
  final String? pos; // 词性标签，如 "n."、"v."，可能为 null
  final String text; // 释义文本

  const DefinitionEntry({this.pos, required this.text});
}

/// 一组中文翻译（按词性 + 领域分组）
class TranslationGroup {
  final String? pos;     // 词性标签，如 "n."、"vt."
  final String? domain;  // 领域标记，如 "计"（计算机）、"医"（医学）
  final List<String> items; // 翻译项列表

  const TranslationGroup({
    this.pos,
    this.domain,
    required this.items,
  });

  String get label {
    final parts = <String>[];
    if (pos != null) parts.add(pos!);
    if (domain != null) parts.add('[$domain]');
    return parts.join(' ');
  }
}

/// 结构化词形变化
class ExchangeData {
  final String? pastTense;
  final String? pastParticiple;
  final String? presentParticiple;
  final String? plural;
  final String? thirdPerson;
  final String? comparative;
  final String? superlative;
  final String? baseForm;
  final String? variant;

  const ExchangeData({
    this.pastTense,
    this.pastParticiple,
    this.presentParticiple,
    this.plural,
    this.thirdPerson,
    this.comparative,
    this.superlative,
    this.baseForm,
    this.variant,
  });

  bool get hasAny => pastTense != null || pastParticiple != null ||
      presentParticiple != null || plural != null || thirdPerson != null ||
      comparative != null || superlative != null;
}

/// 词性频率
class PosEntry {
  final String pos;       // 词性代码，如 "n"、"v"
  final String label;     // 中文标签，如 "名词"、"动词"
  final int? frequency;   // 频率百分比 0-100

  const PosEntry({
    required this.pos,
    required this.label,
    this.frequency,
  });
}
