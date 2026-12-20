import { createElement } from "lwc";
import XbpmProcessLauncher, { toError } from "c/xbpmProcessLauncher";
import getProcesses from "@salesforce/apex/XbpmLauncherController.getProcesses";
import startRun from "@salesforce/apex/XbpmLauncherController.startRun";
import getRun from "@salesforce/apex/XbpmLauncherController.getRun";
import getConfig from "@salesforce/apex/XbpmLauncherController.getConfig";

jest.mock("@salesforce/apex/XbpmLauncherController.getProcesses", () => ({ default: jest.fn() }), {
  virtual: true
});
jest.mock("@salesforce/apex/XbpmLauncherController.startRun", () => ({ default: jest.fn() }), {
  virtual: true
});
jest.mock("@salesforce/apex/XbpmLauncherController.getRun", () => ({ default: jest.fn() }), {
  virtual: true
});
jest.mock("@salesforce/apex/XbpmLauncherController.getConfig", () => ({ default: jest.fn() }), {
  virtual: true
});

const PROCESSES = [
  {
    id: "p-1",
    name: "Account summary",
    description: "Short summary of the account",
    input_key: "context",
    inputs: [
      { key: "context", label: "Context", type: "textarea", required: true },
      {
        key: "tone",
        label: "Tone",
        type: "choice",
        required: true,
        options: [{ key: "short", label: "Short" }]
      },
      { key: "urgent", label: "Urgent", type: "boolean", required: false }
    ]
  },
  { id: "p-2", name: "Translate", description: "", input_key: "", inputs: [] }
];

const flush = () => new Promise((resolve) => setTimeout(resolve, 0));

async function mount(props = {}) {
  const element = createElement("c-xbpm-process-launcher", { is: XbpmProcessLauncher });
  Object.assign(element, props);
  document.body.appendChild(element);
  await flush();
  return element;
}

const $ = (element, selector) => element.shadowRoot.querySelector(selector);
const $$ = (element, selector) => [...element.shadowRoot.querySelectorAll(selector)];

describe("c-xbpm-process-launcher", () => {
  beforeEach(() => {
    getProcesses.mockResolvedValue(JSON.stringify(PROCESSES));
    getConfig.mockResolvedValue({
      pollSeconds: 2,
      signInUrl: "/lightning/settings/personal/ExternalCredentials/home"
    });
  });

  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
    jest.useRealTimers();
  });

  it("lists processes and filters them by the search", async () => {
    const element = await mount();
    expect($$(element, "button.process")).toHaveLength(2);

    const search = $(element, "lightning-input");
    search.value = "summary";
    search.dispatchEvent(new CustomEvent("change"));
    await flush();
    expect($$(element, "button.process").map((b) => b.dataset.id)).toEqual(["p-1"]);

    search.value = "nothing like this";
    search.dispatchEvent(new CustomEvent("change"));
    await flush();
    expect($(element, ".empty").textContent).toBe("c.Xbpm_No_Match");
  });

  it("on a record page the record fills the text field and the run is followed to the result", async () => {
    jest.useFakeTimers();
    startRun.mockResolvedValue(
      JSON.stringify({
        id: "r-1",
        name: "Account summary",
        status: "running",
        summary: "Parameters: tone",
        url: "https://x/runs/r-1"
      })
    );
    getRun.mockResolvedValue(
      JSON.stringify({
        id: "r-1",
        name: "Account summary",
        status: "succeeded",
        result: "All good",
        url: "https://x/runs/r-1"
      })
    );
    const element = createElement("c-xbpm-process-launcher", { is: XbpmProcessLauncher });
    element.recordId = "001000000000001AAA";
    document.body.appendChild(element);
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();

    $(element, 'button.process[data-id="p-1"]').click();
    await Promise.resolve();
    const names = $$(element, "[data-field]").map((f) => f.name);
    expect(names).toEqual(["tone", "urgent"]);
    expect($(element, ".note").textContent).toBe("c.Xbpm_Record_Note");

    const tone = $(element, "lightning-combobox");
    tone.reportValidity = () => true;
    tone.dispatchEvent(new CustomEvent("change", { detail: { value: "short" } }));
    const urgent = $(element, "lightning-input[data-field]");
    urgent.reportValidity = () => true;
    urgent.checked = true;
    urgent.dispatchEvent(new CustomEvent("change", { detail: {} }));
    await Promise.resolve();

    $(element, "lightning-button.run").click();
    await Promise.resolve();
    await Promise.resolve();
    expect(startRun).toHaveBeenCalledWith({
      processId: "p-1",
      recordId: "001000000000001AAA",
      valuesJson: JSON.stringify({ tone: "short", urgent: true })
    });
    await Promise.resolve();
    expect($(element, ".slds-badge").textContent).toBe("c.Xbpm_Status_running");
    // while it works only the state shows, the summary with parameters is not a result
    expect($(element, ".result")).toBeNull();

    jest.advanceTimersByTime(2000);
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
    expect(getRun).toHaveBeenCalledWith({ runId: "r-1" });
    const formatted = $(element, ".result c-xbpm-formatted-text");
    expect(formatted.text).toBe("All good");
    expect(formatted.baseUrl).toBe("https://x");
    expect(formatted.shadowRoot.textContent).toBe("All good");
    expect($(element, "a.open").href).toBe("https://x/runs/r-1");

    jest.advanceTimersByTime(10000);
    expect(getRun).toHaveBeenCalledTimes(1);
  });

  it("shows the error of a failed run as plain text", async () => {
    startRun.mockResolvedValue(
      JSON.stringify({
        id: "r-2",
        name: "Translate",
        status: "failed",
        error: "**No** model",
        url: "https://x/runs/r-2"
      })
    );
    const element = await mount();
    $(element, 'button.process[data-id="p-2"]').click();
    await flush();
    $(element, "lightning-button.run").click();
    await flush();
    expect($(element, ".failure").textContent).toBe("**No** model");
    expect($(element, "c-xbpm-formatted-text")).toBeNull();
  });

  it("off a record page the text field stays in the form and missing values stop the run", async () => {
    const element = await mount();
    $(element, 'button.process[data-id="p-1"]').click();
    await flush();
    const fields = $$(element, "[data-field]");
    expect(fields.map((f) => f.name)).toEqual(["context", "tone", "urgent"]);
    fields.forEach((f) => {
      f.reportValidity = () => false;
    });
    $(element, "lightning-button.run").click();
    await flush();
    expect(startRun).not.toHaveBeenCalled();
  });

  it("asks the user to sign in when XBPM wants a login", async () => {
    getProcesses.mockRejectedValue({
      body: { message: JSON.stringify({ reason: "login", message: "Sign in first" }) }
    });
    const element = await mount();
    expect($(element, ".error").textContent).toBe("Sign in first");
    expect($(element, "a.sign-in").getAttribute("href")).toBe(
      "/lightning/settings/personal/ExternalCredentials/home"
    );
    expect($(element, "button.process")).toBeNull();
  });

  it("reads plain and JSON errors", () => {
    expect(toError({ body: { message: "Boom" } })).toEqual({
      reason: "error",
      message: "Boom",
      login: false
    });
    expect(toError({ body: { message: '{"reason":"busy","message":"Later"}' } })).toEqual({
      reason: "busy",
      message: "Later",
      login: false
    });
    expect(toError(undefined).message).toBe("c.Xbpm_Error_Generic");
  });
});
