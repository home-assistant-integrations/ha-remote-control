/// Support for the `custom:i18n-card` wrapper: it replaces every `"t:<key>"`
/// string in its `card` with a translation from the `CATALOGUE` object
/// defined in its JavaScript resource module.
library;

/// Language → key → text.
typedef I18nCatalogue = Map<String, Map<String, String>>;

const _fallbackLanguage = 'en';

/// Extracts the `CATALOGUE = { lang: { key: "text", … }, … }` object literal
/// from an i18n-card module. Returns an empty catalogue when the source has
/// none or it cannot be read.
I18nCatalogue extractI18nCatalogue(String source) {
  final start = RegExp(r'\bCATALOGUE\s*=\s*\{').firstMatch(source);
  if (start == null) return const {};
  try {
    final scanner = _Scanner(source, start.end - 1);
    final value = scanner.object();
    final result = <String, Map<String, String>>{};
    for (final MapEntry(:key, value: block) in value.entries) {
      if (block is! Map<String, Object?>) continue;
      result[key] = {
        for (final MapEntry(:key, :value) in block.entries)
          if (value is String) key: value,
      };
    }
    return result;
  } on FormatException {
    return const {};
  }
}

/// Translates i18n-card configs the way the card does: the language is the
/// full tag if available, else its base language, else `en`; keys come from
/// the card's own `translations`, then the catalogue, then `en`, and finally
/// a readable form of the key.
class I18nTranslator {
  I18nTranslator(this.catalogue, this.localeTag);

  final I18nCatalogue catalogue;

  /// Device locale, e.g. `de-CH`.
  final String localeTag;

  /// Language picked from the catalogue for [localeTag].
  String get language => _pick(catalogue.keys.toSet());

  String _pick(Set<String> available) {
    final full = localeTag.replaceAll('_', '-');
    if (available.contains(full)) return full;
    final base = full.split('-').first;
    return available.contains(base) ? base : _fallbackLanguage;
  }

  /// Returns [value] with every `t:<key>` string translated. [overrides] is
  /// the i18n-card's `translations` option (language → key → text).
  Object? translateCard(Object? value, {Object? overrides}) {
    final extra = _stringMaps(overrides);
    final lang = _pick({...catalogue.keys, ...extra.keys});
    final dict = {...?catalogue[lang], ...?extra[lang]};
    final fallback = catalogue[_fallbackLanguage] ?? const {};

    Object? walk(Object? v) {
      if (v is String) {
        if (!v.startsWith('t:')) return v;
        final key = v.substring(2);
        return dict[key] ?? fallback[key] ?? readableKey(key);
      }
      if (v is List) return [for (final item in v) walk(item)];
      if (v is Map) {
        return {for (final e in v.entries) '${e.key}': walk(e.value)};
      }
      return v;
    }

    return walk(value);
  }
}

/// `volume_down` → `Volume down`.
String readableKey(String key) {
  final words = key.replaceAll(RegExp(r'[_\-.]+'), ' ').trim();
  if (words.isEmpty) return key;
  return words[0].toUpperCase() + words.substring(1);
}

Map<String, Map<String, String>> _stringMaps(Object? v) {
  if (v is! Map) return const {};
  return {
    for (final e in v.entries)
      if (e.value is Map)
        '${e.key}': {
          for (final i in (e.value as Map).entries)
            if (i.value is String) '${i.key}': i.value as String,
        },
  };
}

/// Minimal reader for JavaScript object literals with string values. Other
/// values (numbers, identifiers, calls) are skipped; comments are ignored.
class _Scanner {
  _Scanner(this.s, this.i);

  final String s;
  int i;

  Never _fail() => throw const FormatException('Unreadable catalogue');

  void _skipSpace() {
    while (i < s.length) {
      if (s.startsWith('//', i)) {
        final end = s.indexOf('\n', i);
        i = end < 0 ? s.length : end + 1;
      } else if (s.startsWith('/*', i)) {
        final end = s.indexOf('*/', i + 2);
        if (end < 0) _fail();
        i = end + 2;
      } else if (s[i].trim().isEmpty) {
        i++;
      } else {
        return;
      }
    }
  }

  void _expect(String c) {
    _skipSpace();
    if (i >= s.length || s[i] != c) _fail();
    i++;
  }

  Map<String, Object?> object() {
    _expect('{');
    final result = <String, Object?>{};
    while (true) {
      _skipSpace();
      if (i >= s.length) _fail();
      if (s[i] == '}') {
        i++;
        return result;
      }
      final key = _key();
      _expect(':');
      result[key] = _value();
      _skipSpace();
      if (i < s.length && s[i] == ',') i++;
    }
  }

  String _key() {
    _skipSpace();
    if (i >= s.length) _fail();
    if (s[i] == '"' || s[i] == "'") return _string();
    final m = RegExp(r'[A-Za-z_$][\w$-]*').matchAsPrefix(s, i);
    if (m == null) _fail();
    i = m.end;
    return m[0]!;
  }

  Object? _value() {
    _skipSpace();
    if (i >= s.length) _fail();
    final c = s[i];
    if (c == '{') return object();
    if (c == '"' || c == "'" || c == '`') return _string();
    // Anything else (number, identifier, call…): skip to the next separator
    // at this nesting level.
    var depth = 0;
    while (i < s.length) {
      final ch = s[i];
      if (ch == '"' || ch == "'" || ch == '`') {
        _string();
        continue;
      }
      if (ch == '(' || ch == '[' || ch == '{') depth++;
      if (ch == ')' || ch == ']' || ch == '}') {
        if (depth == 0) return null;
        depth--;
      }
      if (ch == ',' && depth == 0) return null;
      i++;
    }
    _fail();
  }

  String _string() {
    final quote = s[i++];
    final out = StringBuffer();
    while (i < s.length) {
      final c = s[i++];
      if (c == quote) return out.toString();
      if (c != r'\') {
        out.write(c);
        continue;
      }
      if (i >= s.length) _fail();
      final e = s[i++];
      switch (e) {
        case 'n':
          out.write('\n');
        case 't':
          out.write('\t');
        case 'r':
          out.write('\r');
        case 'u':
          final hex = s.length >= i + 4 ? s.substring(i, i + 4) : '';
          final code = int.tryParse(hex, radix: 16);
          if (code == null) _fail();
          out.writeCharCode(code);
          i += 4;
        default:
          out.write(e);
      }
    }
    _fail();
  }
}
