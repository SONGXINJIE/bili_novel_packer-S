import 'package:bili_novel_packer/extension/node_wrap_extension.dart';
import 'package:html/dom.dart';

class HTMLUtil {
  static void _walk(Element root, Element? Function(Element e) handler) {
    if (root.children.isNotEmpty) {
      for (var child in root.children) {
        _walk(child, handler);
      }
    } else {
      var el = handler(root);
      if (el == null) {
        root.remove();
      } else {
        root.replaceWith(el);
      }
    }
  }

  static void removeElements(List<Element> elements) {
    for (var element in elements) {
      element.remove();
    }
  }

  static void removeLineBreak(Element element) {
    _walk(element, (e) {
      e.text = e.text.replaceAll("\n", "");
      return e;
    });
  }

  static void removeWhiteSpace(Element element) {
    String remove(String text) {
      for (var ws in _whiteSpaces) {
        text = text.replaceAll(ws, "");
      }
      return text;
    }

    _walk(element, (e) {
      e.text = remove(e.text);
      return e;
    });
  }

  static void wrapDuoKanImage(Element element) {
    var imgList = element.querySelectorAll("img");
    for (var img in imgList) {
      img.wrap('<div class="duokan-image-single"></div>');
    }
  }

  /// 删除无文本且无图片的空段落。
  /// 洗牌还原/站点模板可能残留空 <p>（含纯空白），在 EPUB 中渲染为多余空行。
  static void removeEmptyParagraphs(Element element) {
    List<Element> pList = element.querySelectorAll("p").toList();
    for (var p in pList) {
      bool hasImage = p.querySelector("img") != null;
      if (!hasImage && p.text.trim().isEmpty) {
        p.remove();
      }
    }
  }

  /// 构建章节标题元素。
  /// 章节标题来自远程站点数据，必须通过 text 属性写入（自动转义），
  /// 不能拼接进 Element.html，否则含 "<" 的标题会注入任意标签破坏 EPUB 内容。
  static Element buildChapterTitle(String title) {
    return Element.tag("div")
      ..classes.add("chapter-title")
      ..text = title;
  }

  static void unwrap(Element element) {
    var childNodes = element.nodes;
    for (var childNode in childNodes) {
      element.parent!.insertBefore(childNode.clone(true), element);
    }
    element.remove();
  }

  static void removeElementsByPattern(
    Element element,
    String pattern, {
    bool matchId = false,
    bool matchTagName = true,
    bool matchClassName = false,
  }) {
    String id = element.id;
    String tagName = element.localName ?? '';
    String className = element.className;
    RegExp regExp = RegExp(pattern);
    if (matchId && regExp.hasMatch(id)) {
      element.remove();
      return;
    }
    if (matchTagName && regExp.hasMatch(tagName)) {
      element.remove();
      return;
    }
    if (matchClassName && regExp.hasMatch(className)) {
      element.remove();
      return;
    }
    if (element.children.isNotEmpty) {
      for (var e in element.children) {
        removeElementsByPattern(e, pattern);
      }
    }
  }

  static void unescape(Element element) {
    _walk(element, (e) {
      e.text = _unescape(e.text);
      return e;
    });
  }

  static String _unescape(String text) {
    _unescapeTable.forEach((key, value) {
      text = text.replaceAll(key, value);
    });
    return text;
  }
}

const List<String> _whiteSpaces = [
  "\u0020",
  "\u00A0",
  "\u2000",
  "\u2001",
  "\u2002",
  "\u2003",
  "\u2004",
  "\u2005",
  "\u2006",
  "\u2007",
  "\u2008",
  "\u2009",
  "\u200A",
  "\u200B",
  "\u200C",
  "\u200D",
  "\u200E",
  "\u200F",
  "\u2060",
  "\uFEFF",
  "\u180E",
  "\u202F",
  "\u205F",
  "\u3000",
];

const Map<String, String> _unescapeTable = {
  "&quot;": "\"",
  "＆quot;": "\"",
  "&amp;": "&",
  "＆amp;": "&",
  "&lt;": "<",
  "＆lt;": "<",
  "&gt;": ">",
  "＆gt;": ">",
  "&nbsp;": " ",
  "＆nbsp;": " ",
  "&middot;": "·",
  "＆middot;": "·",
  "&raquo;": "?",
  "＆raquo;": "?",
  "&frac14;": "?",
  "＆frac14;": "?",
  "&frac12;": "?",
  "＆frac12;": "?",
  "&frac34;": "?",
  "＆frac34;": "?",
  "&iquest;": "?",
  "＆iquest;": "?",
};
