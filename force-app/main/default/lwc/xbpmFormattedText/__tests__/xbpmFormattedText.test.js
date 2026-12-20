import { createElement } from "lwc";
import XbpmFormattedText, { parse, inline, safeHref } from "c/xbpmFormattedText";

async function mount(text, baseUrl = "") {
  const element = createElement("c-xbpm-formatted-text", { is: XbpmFormattedText });
  element.text = text;
  element.baseUrl = baseUrl;
  document.body.appendChild(element);
  await Promise.resolve();
  return element;
}

const $ = (element, selector) => element.shadowRoot.querySelector(selector);
const $$ = (element, selector) => [...element.shadowRoot.querySelectorAll(selector)];

describe("c-xbpm-formatted-text", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
  });

  it("draws headings, paragraphs, lists, code, quotes, tables and rules", async () => {
    const element = await mount(
      [
        "# Summary",
        "",
        "The account is **active** and *growing*,",
        "see `ACC-1`.",
        "",
        "- first",
        "  - nested",
        "- [x] done",
        "",
        "1. one",
        "2. two",
        "",
        "> quoted",
        "",
        "| Name | Amount |",
        "|------|-------:|",
        "| Acme | 10 |",
        "",
        "---",
        "```",
        "x < y",
        "```"
      ].join("\n")
    );
    const heading = $(element, ".md-h");
    expect(heading.getAttribute("role")).toBe("heading");
    expect(heading.getAttribute("aria-level")).toBe("1");
    expect(heading.textContent).toBe("Summary");

    const para = $(element, ".md-p");
    expect($(element, ".md-p .md-b").textContent).toBe("active");
    expect($(element, ".md-p .md-i").textContent).toBe("growing");
    expect($(element, ".md-p .md-code").textContent).toBe("ACC-1");
    expect(para.querySelectorAll("br")).toHaveLength(1);

    const items = $$(element, ".md-item");
    expect(items.map((i) => i.querySelector(".md-marker").textContent)).toEqual(["•", "◦", "☑", "1.", "2."]);
    expect(items[1].classList.contains("md-level-1")).toBe(true);
    expect(items[2].querySelector(".md-item-text").textContent).toBe("done");

    expect($(element, ".md-quote").textContent).toBe("quoted");
    expect($$(element, "th").map((c) => c.textContent)).toEqual(["Name", "Amount"]);
    expect($$(element, "td").map((c) => c.textContent)).toEqual(["Acme", "10"]);
    expect($$(element, "td")[1].classList.contains("md-right")).toBe(true);
    expect($(element, "hr")).not.toBeNull();
    expect($(element, "pre").textContent).toBe("x < y");
  });

  it("keeps HTML and unsafe links as text", async () => {
    const element = await mount(
      "<img src=x onerror=alert(1)> [bad](javascript:alert(1)) [ok](https://ex.com/r) [run](/runs/1) [far](//evil.example.com)",
      "https://xbpm.example.com"
    );
    expect($(element, "img")).toBeNull();
    const links = $$(element, "a");
    expect(links.map((a) => a.getAttribute("href"))).toEqual([
      "https://ex.com/r",
      "https://xbpm.example.com/runs/1"
    ]);
    links.forEach((a) => {
      expect(a.target).toBe("_blank");
      expect(a.rel).toBe("noopener noreferrer");
    });
    expect(element.shadowRoot.textContent).toContain("<img src=x onerror=alert(1)>");
    expect(element.shadowRoot.textContent).toContain("bad");
    // eslint-disable-next-line no-script-url
    expect(element.shadowRoot.textContent).not.toContain("javascript:");
  });

  it("links bare addresses without the punctuation after them", () => {
    expect(inline("See https://ex.com/a.")).toEqual([
      { k: 0, text: "See ", cls: "" },
      { k: 1, text: "https://ex.com/a", href: "https://ex.com/a" },
      { k: 2, text: ".", cls: "" }
    ]);
  });

  it("reads escapes, line breaks in cells and math with stars as text", () => {
    expect(
      inline("\\*not italic\\*")
        .map((p) => p.text)
        .join("")
    ).toBe("*not italic*");
    expect(inline("2 * 3 * 4")).toEqual([{ k: 0, text: "2 * 3 * 4", cls: "" }]);
    expect(inline("a<br>b").map((p) => !!p.br)).toEqual([false, true, false]);
  });

  it("keeps a numbered list going across blank lines and stops at a paragraph", () => {
    const blocks = parse("1. a\n\n2. b\n\nAfter");
    expect(blocks.map((b) => (b.isList ? "list" : "text"))).toEqual(["list", "text"]);
    expect(blocks[0].items.map((i) => i.marker)).toEqual(["1.", "2."]);
  });

  it("allows only web, mail and XBPM links", () => {
    expect(safeHref("https://a.b", "")).toBe("https://a.b");
    expect(safeHref("mailto:a@b.c", "")).toBe("mailto:a@b.c");
    expect(safeHref("/runs/1", "")).toBe("");
    expect(safeHref("/\\evil.com", "https://x")).toBe("");
    expect(safeHref("data:text/html,x", "https://x")).toBe("");
  });

  it("shows nothing for an empty text", async () => {
    const element = await mount("");
    expect($$(element, ".md-block")).toHaveLength(0);
  });
});
