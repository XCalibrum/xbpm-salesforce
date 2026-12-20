import { LightningElement, api } from "lwc";

/**
 * Shows Markdown from XBPM (the result an agent writes) without innerHTML: the text is parsed into plain data
 * and the template draws it, so markup in the answer stays text. Headings, paragraphs, lists (nested, numbered,
 * tasks), quotes, code, tables, rules, **bold**, *italic*, ~~strike~~, `code`, [links](https://...) and bare
 * addresses. Links open in a new tab; only http(s) and mailto are links, and an XBPM address starting with
 * one slash (for example [run](/runs/1)) goes to the XBPM given in base-url.
 */

const FENCE = /^\s{0,3}(```|~~~)/;
const HEADING = /^\s{0,3}(#{1,6})\s+(.*?)(\s+#+)?\s*$/;
const RULE = /^\s{0,3}([-*_])(\s*\1){2,}\s*$/;
const QUOTE = /^\s{0,3}>\s?(.*)$/;
const ITEM = /^(\s*)([-*+]|\d{1,9}[.)])\s+(.*)$/;
const TASK = /^\[([ xX])\]\s+(.*)$/;
const TABLE_RULE = /^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$/;
const INLINE =
  /(\\[\\`*_~[\]()#+\-.!|>]|<br\s*\/?>|`[^`\n]+`|\*\*\*[^*\n]+\*\*\*|\*\*[^*\n]+\*\*|~~[^~\n]+~~|\*(?![\s*])[^*\n]*?[^\s*\\]\*|\*[^\s*]\*|\[[^\]\n]+\]\([^)\s]+\)|https?:\/\/[^\s<>"'`)\]]+)/g;
const TRAILING = /[.,;:!?]+$/;
const MAX_LEVEL = 3;

/** A link target the browser may open, or "" (javascript:, data: and other schemes stay text). */
export function safeHref(target, base) {
  if (/^https?:\/\/[^\s]+$/i.test(target) || /^mailto:[^\s]+$/i.test(target)) {
    return target;
  }
  // one slash is an XBPM screen; "//" and "/\" are read by browsers as another server
  if (base && /^\/(?![/\\])/.test(target)) {
    return base.replace(/\/+$/, "") + target;
  }
  return "";
}

function pushText(out, text, cls = "") {
  if (text) {
    out.push({ k: out.length, text, cls });
  }
}

/** Inline Markdown of one line, appended to out as {text, cls} | {text, href} | {br}. */
export function inline(text, base, out = []) {
  let last = 0;
  for (const m of text.matchAll(INLINE)) {
    const token = m[0];
    pushText(out, text.slice(last, m.index));
    last = m.index + token.length;
    if (token.startsWith("\\")) {
      pushText(out, token.slice(1));
    } else if (token.startsWith("<")) {
      out.push({ k: out.length, br: true });
    } else if (token.startsWith("`")) {
      pushText(out, token.slice(1, -1), "md-code");
    } else if (token.startsWith("***")) {
      pushText(out, token.slice(3, -3), "md-b md-i");
    } else if (token.startsWith("**")) {
      pushText(out, token.slice(2, -2), "md-b");
    } else if (token.startsWith("~~")) {
      pushText(out, token.slice(2, -2), "md-s");
    } else if (token.startsWith("*")) {
      pushText(out, token.slice(1, -1), "md-i");
    } else if (token.startsWith("[")) {
      const close = token.indexOf("](");
      const label = token.slice(1, close);
      const href = safeHref(token.slice(close + 2, -1), base);
      if (href) {
        out.push({ k: out.length, text: label, href });
      } else {
        pushText(out, label);
      }
    } else {
      const trailing = (token.match(TRAILING) || [""])[0];
      const href = token.slice(0, token.length - trailing.length);
      out.push({ k: out.length, text: href, href });
      pushText(out, trailing);
    }
  }
  pushText(out, text.slice(last));
  return out;
}

/** Several lines as one run of inline parts with line breaks between them. */
function lines(list, base) {
  const out = [];
  list.forEach((line, n) => {
    if (n > 0) {
      out.push({ k: out.length, br: true });
    }
    inline(line.trim(), base, out);
  });
  return out;
}

function cells(line) {
  let row = line.trim().replace(/\\\|/g, "\uE000");
  if (row.startsWith("|")) {
    row = row.slice(1);
  }
  if (row.endsWith("|")) {
    row = row.slice(0, -1);
  }
  return row.split("|").map((c) => c.replace(/\uE000/g, "|").trim());
}

function align(rule) {
  return cells(rule).map((c) => {
    const left = c.startsWith(":");
    const right = c.endsWith(":");
    if (left && right) {
      return "md-center";
    }
    return right ? "md-right" : "";
  });
}

function isTableStart(list, i) {
  return (
    list[i].includes("|") && i + 1 < list.length && list[i + 1].includes("|") && TABLE_RULE.test(list[i + 1])
  );
}

function startsBlock(list, i) {
  const line = list[i];
  return (
    FENCE.test(line) ||
    HEADING.test(line) ||
    RULE.test(line) ||
    QUOTE.test(line) ||
    ITEM.test(line) ||
    isTableStart(list, i)
  );
}

function width(spaces) {
  return spaces.replace(/\t/g, "    ").length;
}

/** Markdown as a list of blocks for the template. */
export function parse(text, base) {
  const list = String(text || "")
    .replace(/\r\n?/g, "\n")
    .split("\n");
  const blocks = [];
  const add = (block) => blocks.push({ k: blocks.length, ...block });
  let i = 0;
  while (i < list.length) {
    const line = list[i];
    let m;
    if (!line.trim()) {
      i += 1;
    } else if ((m = line.match(FENCE))) {
      const code = [];
      i += 1;
      while (i < list.length && !list[i].trim().startsWith(m[1])) {
        code.push(list[i]);
        i += 1;
      }
      i += 1;
      add({ isCode: true, code: code.join("\n") });
    } else if ((m = line.match(HEADING))) {
      const level = m[1].length;
      add({
        isText: true,
        cls: `md-h md-h${Math.min(level, 4)}`,
        role: "heading",
        level: String(level),
        parts: inline(m[2], base)
      });
      i += 1;
    } else if (RULE.test(line)) {
      add({ isRule: true });
      i += 1;
    } else if (isTableStart(list, i)) {
      const head = cells(line);
      const aligned = align(list[i + 1]);
      const cell = (value, n) => ({ k: n, cls: aligned[n] || "", parts: inline(value, base) });
      const rows = [];
      i += 2;
      while (i < list.length && list[i].trim() && list[i].includes("|")) {
        const values = cells(list[i]);
        rows.push({ k: rows.length, cells: head.map((ignored, n) => cell(values[n] || "", n)) });
        i += 1;
      }
      add({ isTable: true, head: head.map(cell), rows });
    } else if (QUOTE.test(line)) {
      const quoted = [];
      while (i < list.length && (m = list[i].match(QUOTE))) {
        quoted.push(m[1]);
        i += 1;
      }
      add({ isText: true, cls: "md-quote", parts: lines(quoted, base) });
    } else if (ITEM.test(line)) {
      const items = [];
      const stack = [];
      while (i < list.length) {
        const current = list[i];
        if ((m = current.match(ITEM))) {
          const w = width(m[1]);
          while (stack.length && w < stack[stack.length - 1]) {
            stack.pop();
          }
          if (!stack.length || w > stack[stack.length - 1]) {
            stack.push(w);
          }
          const level = Math.min(stack.length - 1, MAX_LEVEL);
          const ordered = /\d/.test(m[2]);
          const task = m[3].match(TASK);
          let marker = level % 2 ? "◦" : "•";
          if (task) {
            marker = task[1] === " " ? "☐" : "☑";
          } else if (ordered) {
            marker = `${parseInt(m[2], 10)}.`;
          }
          items.push({ marker, level, text: [task ? task[2] : m[3]] });
          i += 1;
        } else if (current.trim() && /^\s/.test(current) && !startsBlock(list, i)) {
          // an indented line goes on with the item above
          items[items.length - 1].text.push(current);
          i += 1;
        } else if (!current.trim()) {
          let next = i + 1;
          while (next < list.length && !list[next].trim()) {
            next += 1;
          }
          if (next < list.length && ITEM.test(list[next])) {
            i = next;
          } else {
            break;
          }
        } else {
          break;
        }
      }
      add({
        isList: true,
        items: items.map((item, n) => ({
          k: n,
          marker: item.marker,
          cls: `md-item md-level-${item.level}`,
          parts: inline(item.text.map((t) => t.trim()).join(" "), base)
        }))
      });
    } else {
      const para = [];
      while (i < list.length && list[i].trim() && !startsBlock(list, i)) {
        para.push(list[i]);
        i += 1;
      }
      add({ isText: true, cls: "md-p", parts: lines(para, base) });
    }
  }
  return blocks;
}

export default class XbpmFormattedText extends LightningElement {
  /** Markdown to show. */
  @api text = "";
  /** XBPM address for links that start with one slash; without it such links stay text. */
  @api baseUrl = "";

  get blocks() {
    return parse(this.text, this.baseUrl);
  }
}
