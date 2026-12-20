import { LightningElement, api } from "lwc";
import getProcesses from "@salesforce/apex/XbpmLauncherController.getProcesses";
import startRun from "@salesforce/apex/XbpmLauncherController.startRun";
import getRun from "@salesforce/apex/XbpmLauncherController.getRun";
import getConfig from "@salesforce/apex/XbpmLauncherController.getConfig";
import TITLE from "@salesforce/label/c.Xbpm_Title";
import SEARCH from "@salesforce/label/c.Xbpm_Search";
import EMPTY from "@salesforce/label/c.Xbpm_Empty";
import NO_MATCH from "@salesforce/label/c.Xbpm_No_Match";
import LOADING from "@salesforce/label/c.Xbpm_Loading";
import RUN from "@salesforce/label/c.Xbpm_Run";
import BACK from "@salesforce/label/c.Xbpm_Back";
import RUN_ANOTHER from "@salesforce/label/c.Xbpm_Run_Another";
import RECORD_NOTE from "@salesforce/label/c.Xbpm_Record_Note";
import OPEN from "@salesforce/label/c.Xbpm_Open";
import SIGN_IN from "@salesforce/label/c.Xbpm_Sign_In";
import STATUS_RUNNING from "@salesforce/label/c.Xbpm_Status_running";
import STATUS_WAITING_TIME from "@salesforce/label/c.Xbpm_Status_waiting_time";
import STATUS_WAITING_HUMAN from "@salesforce/label/c.Xbpm_Status_waiting_human";
import STATUS_SUCCEEDED from "@salesforce/label/c.Xbpm_Status_succeeded";
import STATUS_FAILED from "@salesforce/label/c.Xbpm_Status_failed";
import STATUS_CANCELLED from "@salesforce/label/c.Xbpm_Status_cancelled";
import ERROR_GENERIC from "@salesforce/label/c.Xbpm_Error_Generic";

/** States after which the component stops asking (a person in XBPM takes over a waiting run). */
const FINAL = new Set(["succeeded", "failed", "cancelled", "waiting_human"]);
const STATUS = {
  running: { label: STATUS_RUNNING, theme: "slds-badge" },
  waiting_time: { label: STATUS_WAITING_TIME, theme: "slds-badge" },
  waiting_human: { label: STATUS_WAITING_HUMAN, theme: "slds-badge slds-theme_warning" },
  succeeded: { label: STATUS_SUCCEEDED, theme: "slds-badge slds-theme_success" },
  failed: { label: STATUS_FAILED, theme: "slds-badge slds-theme_error" },
  cancelled: { label: STATUS_CANCELLED, theme: "slds-badge" }
};
const INPUT_TYPE = { number: "number", amount: "number", date: "date", boolean: "checkbox" };

/** Error from Apex as {reason, message}: the controller sends a JSON message, other errors stay as text. */
export function toError(error) {
  const text = (error && error.body && error.body.message) || (error && error.message) || ERROR_GENERIC;
  try {
    const parsed = JSON.parse(text);
    if (parsed && parsed.message) {
      return { reason: parsed.reason || "error", message: parsed.message, login: parsed.reason === "login" };
    }
  } catch (ignored) {
    // plain text message
  }
  return { reason: "error", message: text, login: false };
}

export default class XbpmProcessLauncher extends LightningElement {
  @api recordId;

  processes = [];
  query = "";
  selected;
  values = {};
  run;
  error;
  loading = true;
  starting = false;
  pollSeconds = 3;
  signInUrl = "";
  timer;

  labels = { TITLE, SEARCH, EMPTY, NO_MATCH, LOADING, RUN, BACK, RUN_ANOTHER, OPEN, SIGN_IN };

  connectedCallback() {
    this.load();
  }

  disconnectedCallback() {
    this.stopPolling();
  }

  async load() {
    this.loading = true;
    this.error = undefined;
    // settings first and on their own: the sign in link is needed exactly when the list fails
    try {
      const config = await getConfig();
      this.pollSeconds = (config && config.pollSeconds) || 3;
      this.signInUrl = (config && config.signInUrl) || "";
    } catch (ignored) {
      // defaults stay
    }
    try {
      this.processes = JSON.parse(await getProcesses()) || [];
    } catch (e) {
      this.error = toError(e);
    } finally {
      this.loading = false;
    }
  }

  get showList() {
    return !this.loading && !this.selected && !this.run && !(this.error && this.error.login);
  }

  get filtered() {
    const q = this.query.trim().toLowerCase();
    const all = q
      ? this.processes.filter((p) => `${p.name} ${p.description || ""}`.toLowerCase().includes(q))
      : this.processes;
    return all.map((p) => ({ ...p, hasDescription: !!p.description }));
  }

  get hasProcesses() {
    return this.filtered.length > 0;
  }

  get emptyText() {
    return this.processes.length ? NO_MATCH : EMPTY;
  }

  get showSignIn() {
    return !!(this.error && this.error.login && this.signInUrl);
  }

  handleSearch(event) {
    this.query = event.target.value || "";
  }

  handleSelect(event) {
    const id = event.currentTarget.dataset.id;
    this.selected = this.processes.find((p) => p.id === id);
    this.error = undefined;
    const values = {};
    for (const f of this.selected.inputs || []) {
      if (f.default !== undefined) {
        values[f.key] = f.default;
      }
    }
    this.values = values;
  }

  /** On a record page the record fills the process text field, so the form does not ask for it. */
  get usesRecord() {
    return !!(this.recordId && this.selected && this.selected.input_key);
  }

  get fields() {
    const inputs = (this.selected && this.selected.inputs) || [];
    return inputs
      .filter((f) => !(this.usesRecord && f.key === this.selected.input_key))
      .map((f) => {
        const options = (f.options || []).map((o) => ({ label: o.label, value: o.key }));
        const value = this.values[f.key];
        return {
          ...f,
          options,
          value: f.type === "multi" ? value || [] : value,
          checked: value === true,
          isChoice: f.type === "choice" && options.length > 0,
          isMulti: f.type === "multi" && options.length > 0,
          isTextarea: f.type === "textarea",
          isCheckbox: f.type === "boolean",
          inputType: INPUT_TYPE[f.type] || "text",
          step: f.type === "amount" ? "0.01" : "any"
        };
      });
  }

  get recordNote() {
    if (!this.usesRecord) {
      return "";
    }
    const field = (this.selected.inputs || []).find((f) => f.key === this.selected.input_key);
    return RECORD_NOTE.replace("{0}", field ? field.label : this.selected.input_key);
  }

  handleField(event) {
    const key = event.target.name;
    const value = event.target.type === "checkbox" ? event.target.checked : event.detail.value;
    this.values = { ...this.values, [key]: value };
  }

  handleBack() {
    this.selected = undefined;
    this.error = undefined;
  }

  async handleRun() {
    const inputs = [...this.template.querySelectorAll("[data-field]")];
    const valid = inputs.reduce((ok, input) => input.reportValidity() && ok, true);
    if (!valid) {
      return;
    }
    this.starting = true;
    this.error = undefined;
    try {
      const started = await startRun({
        processId: this.selected.id,
        recordId: this.recordId,
        valuesJson: JSON.stringify(this.values)
      });
      this.run = JSON.parse(started);
      this.schedule();
    } catch (e) {
      this.error = toError(e);
    } finally {
      this.starting = false;
    }
  }

  schedule() {
    this.stopPolling();
    if (this.run && !FINAL.has(this.run.status)) {
      // asking XBPM again after a pause: the bridge to XBPM does not pass server sent events
      // eslint-disable-next-line @lwc/lwc/no-async-operation
      this.timer = setTimeout(() => this.poll(), this.pollSeconds * 1000);
    }
  }

  async poll() {
    try {
      this.run = JSON.parse(await getRun({ runId: this.run.id }));
      this.schedule();
    } catch (e) {
      this.error = toError(e);
    }
  }

  stopPolling() {
    if (this.timer) {
      clearTimeout(this.timer);
      this.timer = undefined;
    }
  }

  get showForm() {
    return !!this.selected && !this.run;
  }

  get showRun() {
    return !!this.run;
  }

  get status() {
    return STATUS[this.run && this.run.status] || STATUS.running;
  }

  get isWorking() {
    return !!this.run && !FINAL.has(this.run.status);
  }

  get resultText() {
    // while it works the summary holds only the parameters, so the text waits for the result
    if (!this.run || this.run.status === "running" || this.run.status === "waiting_time") {
      return "";
    }
    return this.run.status === "failed" ? this.run.error || "" : this.run.result || this.run.summary || "";
  }

  get isFailed() {
    return !!this.run && this.run.status === "failed";
  }

  /** XBPM address of the run, for links in the result that point to an XBPM screen (/runs/...). */
  get xbpmOrigin() {
    try {
      return new URL(this.run.url).origin;
    } catch (ignored) {
      return "";
    }
  }

  handleAnother() {
    this.stopPolling();
    this.run = undefined;
    this.selected = undefined;
    this.values = {};
    this.error = undefined;
  }
}
