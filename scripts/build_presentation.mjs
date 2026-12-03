import fs from "node:fs/promises";
import path from "node:path";
import { createRequire } from "node:module";
import { randomUUID } from "node:crypto";
import { fileURLToPath, pathToFileURL } from "node:url";

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const moduleRoot = process.env.MC_SLIDES_MODULES;
const skill = process.env.MC_SLIDES_SKILL;
const python = process.env.MC_SLIDES_PYTHON;
if (!moduleRoot || !skill || !python) {
  throw new Error("Set MC_SLIDES_MODULES, MC_SLIDES_SKILL and MC_SLIDES_PYTHON to the presentation runtime paths.");
}
process.env.RUNTIME_NODE_MODULES ??= moduleRoot;
const resolve = createRequire(path.join(path.dirname(moduleRoot), "resolve.cjs"));
const { Presentation, PresentationFile } = await import(pathToFileURL(resolve.resolve("@oai/artifact-tool")).href);
const helpers = path.join(skill, "container_tools");
const { finalizePresentation, makeSpeakerNotesParagraphs } = await import(
  pathToFileURL(path.join(helpers, "artifact_tool_utils.mjs")).href
);
const draft = path.join(root, "results", "raw", "slide-build");
await fs.mkdir(draft, { recursive: true });
const deck = Presentation.create({ slideSize: { width: 1280, height: 720 } });

const color = { dark: "#152A3C", ink: "#142B3F", quiet: "#455E70", white: "#FFFFFF", light: "#EDF4F7", teal: "#087D80", silver: "#D1E0E6" };
const font = "Microsoft YaHei";
const source = "MC_OpenEnd MATLAB R2026a 仿真与参数记录";
const invisible = { style: "solid", fill: "none", width: 0 };
const tableOwners = [];

const metrics = await readCsv("results/metrics.csv");
const release = await readCsv("results/release_v03_comparison.csv");
const lookup = new Map(metrics.map(row => [row.Case, row]));
const primary = [["星接", "star_7k"], ["开绕组 S0", "oew_s0_7k"], ["开绕组 S1", "oew_s1_7k"], ["开绕组 S2", "oew_s2_7k"], ["双三相", "dual_7k"]];

function text(s, name, value, x, y, w, h, pt, opts = {}) {
  if (["Title", "Subtitle"].includes(name) && /[。. ]$/.test(value)) throw new Error(`Trailing punctuation in ${name}`);
  const shape = s.shapes.add({ name, geometry: "textbox", position: { left: x, top: y, width: w, height: h }, line: invisible, fill: "none" });
  shape.text = value;
  shape.text.style = { typeface: font, fontSize: `${pt}pt`, color: opts.color ?? color.ink,
    bold: opts.bold ?? false, italic: opts.italic ?? false, alignment: opts.align ?? "left",
    verticalAlignment: "top", insets: 0, wrap: "square" };
  return shape;
}

function rect(s, name, x, y, w, h, fill) {
  return s.shapes.add({ name, geometry: "rect", position: { left: x, top: y, width: w, height: h }, fill, line: invisible });
}

function notes(s, cues, sources) {
  s.speakerNotes.text = makeSpeakerNotesParagraphs({ cues, sources });
}

function slide(title, subtitle, foot = source) {
  const s = deck.slides.add();
  s.background.fill = color.white;
  rect(s, "Section accent", 56, 48, 7, 56, color.teal);
  text(s, "Title", title, 76, 49, 1144, 64, 32, { bold: true });
  text(s, "Subtitle", subtitle, 76, 122, 1125, 57, 17, { color: color.quiet });
  rect(s, "Footer rule", 76, 654, 1126, 1, color.silver);
  text(s, "Source", foot, 76, 665, 1050, 22, 10, { color: color.quiet, italic: true });
  text(s, "Page", String(deck.slides.items.length), 1156, 665, 46, 22, 10, { align: "right", color: color.quiet });
  return s;
}

function table(s, values, widths, { top = 203, row = 56, size = 16, numeric = [] } = {}) {
  const width = widths.reduce((sum, item) => sum + item, 0);
  const grid = s.tables.add({ rows: values.length, columns: widths.length, left: 76, top, width,
    height: values.length * row, columnWidths: widths, values });
  tableOwners.push(deck.slides.items.length);
  grid.styleOptions = { headerRow: false, bandedRows: false, firstColumn: false };
  grid.borders.assign({ style: "solid", fill: color.silver, width: 0.7 });
  for (let i = 0; i < values.length; i++) {
    grid.rows[i].height = row;
    for (let j = 0; j < widths.length; j++) {
      const cell = grid.getCell(i, j);
      cell.fill = i === 0 ? color.dark : i % 2 ? color.light : color.white;
      cell.text.style = { typeface: font, fontSize: `${size}pt`, bold: i === 0,
        color: i === 0 ? color.white : color.ink, alignment: numeric.includes(j) ? "right" : "left" };
    }
  }
}

function points(s, items, x = 76, y = 219, width = 1120, gap = 105) {
  items.forEach(([title, description], index) => {
    const top = y + index * gap;
    text(s, "Panel heading", title, x, top, width, 35, 19, { bold: true, color: color.teal });
    text(s, "Body", description, x, top + 39, width, gap - 44, 17);
  });
}

async function waveform(s, id, x, y, w, h) {
  try {
    const bytes = await fs.readFile(path.join(root, "results", "figures", `${id}.png`));
    s.images.add({ blob: bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength),
      contentType: "image/png", alt: `R2026a simulation, ${id}`, fit: "contain",
      position: { left: x, top: y, width: w, height: h } });
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
    text(s, "Status", "波形待验证", x + 24, y + 24, w - 48, 42, 22, { color: color.quiet });
  }
}

function number(raw, digits) {
  if (raw === "" || raw === undefined || !Number.isFinite(Number(raw))) return "待验证";
  return Number(raw).toFixed(digits);
}

function value(id, key, digits = 2) {
  const row = lookup.get(id);
  if (!row || row.Status !== "SIM_OK") return "待验证";
  return number(row[key], digits);
}

const cover = deck.slides.add();
cover.background.fill = color.dark;
rect(cover, "Cover accent", 75, 162, 12, 258, color.teal);
text(cover, "Title", "RM108 电驱固定拓扑比较", 110, 192, 1060, 100, 44, { bold: true, color: color.white });
text(cover, "Subtitle", "星接、开绕组与双三相的 MATLAB R2026a 仿真", 112, 302, 1040, 82, 22, { color: color.silver });
text(cover, "Date", "2026 年 12 月 3 日", 112, 412, 520, 38, 16, { color: color.silver, italic: true });
notes(cover, ["以相同 7 kHz 载波和机械工况对照三类固定接线，观察谐波、环流与工程资源。"], ["docs/AGENT_FULL_TASK.md"]);

{
  const s = slide("统一 7 kHz 工况的对比结果", "844 V 共母线，指令 2000 rpm，轴端负载 10 N·m");
  table(s, [["配置", "转速误差 RMS (rpm)", "转矩纹波 RMS (N·m)", "THD5k (%)", "NF50k (%)", "铜耗 (W)"],
    ...primary.map(([label, id]) => [label, value(id, "SpeedErrorRMS_rpm", 3), value(id, "TorqueRippleRMS_Nm", 3),
      value(id, "THD5k_pct"), value(id, "Nonfundamental50k_pct"), value(id, "Copper_W")])],
  [165, 220, 245, 165, 160, 171], { numeric: [1, 2, 3, 4, 5] });
  notes(s, ["THD5k 统计整数倍频。NF50k 含开关相关间谐波。稳态窗口为各运行末 100 ms。"], ["results/metrics.csv，五个 7 kHz 主工况"]);
}

{
  const s = slide("三种固定电气连接", "每次仿真前选择一个 Variant，每个配置使用独立机械轴");
  points(s, [["星接", "一个两电平三相桥驱动三相绕组，三相另一端接到固定浮动星点。"],
    ["开绕组", "同一三相电机引出六端，绕组两端分别接桥。共母线提供物理零序闭合通路。"],
    ["双三相", "两个三相桥分别驱动 ABC 和 XYZ。两组固定星点共用同一六相电机转子。"]], 76, 209, 1090, 122);
  notes(s, ["六相库块的两绕组坐标相差 30°。每组的有效 d/q 控制同时考虑公共和差模。"], ["models/PMSM_Topology_Comparison_R2026a.slx", "docs/model_cleanup_audit.md"]);
}

{
  const s = slide("Star THD v0.3 九个基准点", "5 kHz 整数谐波 THD，固定转速夹具，末 100 ms", "RM108 Star THD v0.3 Release 与 MC_OpenEnd R2026a 复算");
  const values = [["转速 (rpm)", "指令转矩 (N·m)", "发布值 (%)", "原版复算 (%)", "固定星点 (%)", "固定后变化 (百分点)"]];
  for (const row of release) values.push([row.Speed_rpm, row.Torque_Nm, number(row.PublishedTHD5k_pct, 3),
    number(row.NativeTHD5k_pct, 3), number(row.FixedTHD5k_pct, 3), number(row.FixedTHD5k_delta_pp, 3)]);
  if (release.length !== 9) throw new Error("The release evidence must enumerate all nine baseline points.");
  table(s, values, [165, 220, 155, 175, 175, 236], { top: 192, row: 43, size: 15, numeric: [0, 1, 2, 3, 4, 5] });
  notes(s, ["固定星点直接由 PMSM 内部星形连接实现。原 PWM、DQ 电流控制与稳态窗保留。"], ["results/release_v03_comparison.csv", "https://github.com/guojqbq/MC_RM108_Softswitch/releases/tag/rm108-star-thd-v0.3"]);
}

{
  const s = slide("星接运行波形", "比较模型的自由转子与速度闭环，7 kHz 主工况");
  await waveform(s, "star_7k", 76, 182, 690, 454);
  points(s, [["闭环跟踪", `稳态均速 ${value("star_7k", "Speed_rpm", 3)} rpm。`],
    ["轴端负载", `稳态电磁转矩 ${value("star_7k", "Torque_Nm", 3)} N·m，包含粘滞摩擦。`],
    ["电流频谱", `THD5k ${value("star_7k", "THD5k_pct")}%，NF50k ${value("star_7k", "Nonfundamental50k_pct")}%。`]], 798, 216, 402, 125);
  notes(s, ["启动段与最终频谱窗分开计算。曲线来自 Simscape 电机与传感器。"], ["results/figures/star_7k.png", "results/metrics.csv，star_7k"]);
}

{
  const s = slide("开绕组 S0、S1 与 S2 的零序量", "同一 844 V 共母线与 7 kHz，机壳参考简化为主直流负端");
  table(s, [["模式", "u₀ RMS (V)", "i₀ RMS (A)", "端子共模 RMS (V)", "共模峰峰值 (V)", "开关转换次数/s"],
    ...[0, 1, 2].map(mode => { const id = `oew_s${mode}_7k`; return [`S${mode}`, value(id, "U0RMS_V", 3), value(id, "I0RMS_A", 3), value(id, "CMRMS_V"), value(id, "CMPP_V"), value(id, "GateTransitions_per_s", 0)]; })],
  [120, 190, 190, 220, 197, 209], { numeric: [1, 2, 3, 4, 5] });
  points(s, [["调制约束", "S1 令有效驻留段两桥高电平极数相同。S2 使用剩余驻留量修正 i₀。"]], 76, 482, 1100, 100);
  notes(s, ["u₀ 为绕组两端电压之差的三相均值。端子共模则相对主 DC− 测量。两类量可分别变化。"], ["scripts/drive_pwm.m", "results/metrics.csv，oew_s0_7k 至 oew_s2_7k"]);
}

{
  const s = slide("配对调制前后的波形", "同一工况下的三相电流和绕组零序电流");
  text(s, "Panel heading", "S0 基础双桥 PWM", 76, 190, 510, 38, 18, { bold: true });
  text(s, "Panel heading", "S1 配对开关状态", 650, 190, 540, 38, 18, { bold: true });
  await waveform(s, "oew_s0_7k", 67, 235, 553, 395);
  await waveform(s, "oew_s1_7k", 640, 235, 553, 395);
  notes(s, ["两个波形有各自的纵轴范围，模式间振幅大小以 RMS 表为准。"], ["results/figures/oew_s0_7k.png", "results/figures/oew_s1_7k.png"]);
}

{
  const s = slide("双三相运行波形", "30° 固定空间相差，两个物理星点和一台六相 PMSM");
  await waveform(s, "dual_7k", 76, 182, 690, 454);
  points(s, [["铜量等效假设", "两组绕组匝数相同，每相截面积减半，单相电阻取 2Rs。"],
    ["同时闭环", `两组中最大的 dq 跟踪 RMS 误差为 ${value("dual_7k", "DQErrorRMS_A", 3)} A。`],
    ["相电流与铜耗", `最大相电流 ${value("dual_7k", "CurrentRMSMax_A")}\u00a0A RMS，铜耗 ${value("dual_7k", "Copper_W")}\u00a0W。`]],
  798, 220, 402, 125);
  notes(s, ["等效总铜量是模型假设。两组物理电流各自通过传感器反馈。"], ["config/assumptions.md", "results/metrics.csv，dual_7k"]);
}

{
  const s = slide("开绕组零序频谱", "同一 7 kHz 工况，末 100 ms 内的正频率分量");
  await waveform(s, "open_end_zero_sequence_spectrum", 76, 178, 758, 459);
  points(s, [["绕组电压", "配对开关状态压低绕组零序电压。S2 用额外驻留时间修正零序电流。"],
    ["绕组电流", "幅值按每个频率点的 RMS 给出，使用对数纵坐标。各模式的总 RMS 另见指标表。"]], 861, 225, 336, 155);
  notes(s, ["频谱从模型实际电压和电流导出。绘图排除直流点，轴线显示至 50 kHz。"], ["results/figures/open_end_zero_sequence_spectrum.png", "results/raw/study-final-oew/raw/comparison"]);
}

{
  const s = slide("整车电源与单桥电压边界", "双桥各半压与各全压作为独立分源工况");
  const rows = [["供电配置", "各桥指令", "开绕组转速 (rpm)", "开绕组 i₀ (A RMS)", "双三相转速 (rpm)", "双三相 NF50k (%)"]];
  for (const [label, bus, oew, dual] of [["同一整车母线", "共 844 V", "oew_s0_7k", "dual_7k"],
    ["电压预算均分", "隔离 422 V", "iso_oew_split", "iso_dual_split"],
    ["相同单桥 DC-link", "隔离 844 V", "iso_oew_full", "iso_dual_full"]]) {
    rows.push([label, bus, value(oew, "Speed_rpm", 1), value(oew, "I0RMS_A", 5), value(dual, "Speed_rpm", 1), value(dual, "Nonfundamental50k_pct")]);
  }
  table(s, rows, [225, 160, 180, 170, 187, 204], { row: 62, size: 15, numeric: [2, 3, 4, 5] });
  points(s, [["资源约束", "双桥共 12 只开关，隔离供电另需 DC/DC、DC-link 储能和热设计。"]], 76, 488, 1100, 105);
  notes(s, ["共母线场景每台桥仍按全压选耐压。分源高阻参考仅用于定义浮地电位。"], ["config/assumptions.md", "results/metrics.csv，iso_* 与主组"]);
}

{
  const s = slide("动态、弱磁与再生", "动态指标按规定事件与时间窗计算，稳态频谱另行验收");
  const rows = [["场景和指标", "星接", "开绕组 S1", "双三相"]];
  for (const [key, label, field, decimals] of [["speed_step", "转速阶跃 95% 调节时间 (s)", "Settle95_s", 3],
    ["load_step", "负载阶跃转矩 95% 调节时间 (s)", "LoadTorqueSettle95_s", 3],
    ["fw", "12 000 rpm 快速启动的末窗转速 (rpm)", "Speed_rpm", 0],
    ["fw_initialized", "预置 8400 rpm 后的末窗转速 (rpm)", "Speed_rpm", 0],
    ["regen_pos", "正转再生累计回馈 (J)", "Regen_J", 1],
    ["regen_neg", "反转再生累计回馈 (J)", "Regen_J", 1],
    ["drop", "母线跌落后平均电磁转矩 (N·m)", "Torque_Nm", 2]]) {
    rows.push([label, ...["star", "oew", "dual"].map(name => value(`${name}_${key}`, field, decimals))]);
  }
  table(s, rows, [534, 197, 197, 198], { row: 50, numeric: [1, 2, 3] });
  notes(s, ["预置转速记入机器初始状态。12 000 rpm 快速启动工况的三种拓扑均未跟踪至指令值。回馈量为全程净负直流功率积分。"], ["results/metrics.csv，*_speed_step、*_load_step、*_fw*、*_regen_* 与 *_drop"]);
}

{
  const s = slide("PWM 频率与死区敏感性", "频率扫描使用相同频谱口径，零序死区对照使用共母线");
  table(s, [["配置", "7 kHz NF50k (%)", "20 kHz NF50k (%)", "0 μs i₀ RMS (A)", "加死区 i₀ RMS (A)"],
    ["星接，2 μs", value("star_7k", "Nonfundamental50k_pct"), value("star_20k", "Nonfundamental50k_pct"), value("star_7k", "I0RMS_A", 4), value("star_dead_2us", "I0RMS_A", 4)],
    ["开绕组 S1，2 μs", value("oew_s1_7k", "Nonfundamental50k_pct"), value("oew_20k", "Nonfundamental50k_pct"), value("oew_s1_7k", "I0RMS_A", 3), value("oew_dead_2us", "I0RMS_A", 3)],
    ["双三相，2 μs", value("dual_7k", "Nonfundamental50k_pct"), value("dual_20k", "Nonfundamental50k_pct"), value("dual_7k", "I0RMS_A", 4), value("dual_dead_2us", "I0RMS_A", 4)],
    ["开绕组 S2，5 μs", value("oew_s2_7k", "Nonfundamental50k_pct"), "—", value("oew_s2_7k", "I0RMS_A", 3), value("oew_s2_dead_5us", "I0RMS_A", 3)]],
  [260, 209, 235, 210, 212], { numeric: [1, 2, 3, 4] });
  notes(s, ["频率扫描会改变采样周期，频率固定的主对照用来比较拓扑。长横线表示矩阵未定义该组合。"], ["results/metrics.csv，主组、*_20k、*_dead_2us 与 oew_s2_dead_5us"]);
}

{
  const s = slide("开关、接线与损耗口径", "桥侧功率来自仿真电气端口，器件损耗精度取决于标定数据");
  table(s, [["项目", "星接", "开绕组", "双三相"], ["功率开关 / 电机外接线", "6 / 3", "12 / 6", "12 / 6"],
    ["电机相电流测量通道", "3", "3", "6"], ["额外供电资源", "单桥母线", "共母线或隔离分源", "共母线或隔离分源"],
    ["主工况铜耗 (W)", value("star_7k", "Copper_W"), value("oew_s1_7k", "Copper_W"), value("dual_7k", "Copper_W")]],
  [397, 225, 252, 252], { row: 61 });
  notes(s, ["铜耗基于物理相电流和已声明电阻假设。动态开关能量、铁耗、隔离 DC/DC 和热设计都需单独标定。"], ["docs/technical_report.md，供电边界与工程资源", "results/metrics.csv"]);
}

{
  const s = slide("双三相单桥关断与控制重构", "0.22 s 关闭 XYZ 桥门极，0.32 s 将负载提高至 120 N·m");
  await waveform(s, "dual_bridge_shutdown", 75, 182, 710, 453);
  points(s, [["健康绕组接管", "重构控制切换到 ABC 单组电流闭环，指令相电流上限减半。"],
    ["负载保持", `稳态均速 ${value("dual_bridge_shutdown", "Speed_rpm", 3)}\u00a0rpm，电磁转矩 ${value("dual_bridge_shutdown", "Torque_Nm", 3)}\u00a0N·m。`],
    ["停用桥残余电流", `XYZ 最大相 RMS ${value("dual_bridge_shutdown", "Group2CurrentRMSMax_A", 3)}\u00a0A，保护二极管仍在回路中。`]],
  808, 215, 396, 126);
  notes(s, ["关断由夹具直接注入并通知控制器。该工况量化单组绕组接管后的 120 N·m 负载能力。"], ["scripts/configure_bridge_shutdown.m", "results/metrics.csv，dual_bridge_shutdown", "results/figures/dual_bridge_shutdown.png"]);
}

{
  const s = slide("验证结论与适用范围", "统一工况、简化电源和合成六相参数限定了结论");
  const count = primary.filter(([, id]) => lookup.get(id)?.Status === "SIM_OK").length;
  const nativeCount = release.filter(row => Number.isFinite(Number(row.NativeTHD5k_pct)) && row.NativeTHD5k_pct !== "").length;
  const fixedCount = release.filter(row => Number.isFinite(Number(row.FixedTHD5k_pct)) && row.FixedTHD5k_pct !== "").length;
  points(s, [["已运行的对照", `统一 7 kHz 主工况完成 ${count}/5 组。原 Release 复算 ${nativeCount}/9 点，固定星点复算 ${fixedCount}/9 点。`],
    ["开绕组零序环流", `名义死区下，S0 和 S1 的 i₀ RMS 分别为 ${value("oew_s0_7k", "I0RMS_A", 3)} A 和 ${value("oew_s1_7k", "I0RMS_A", 3)} A。`],
    ["工程证据待补", "真实器件热损耗、轴承与 EMC、开相后的重构仍需相应参数及专用模型。"]], 76, 209, 1105, 121);
  notes(s, ["可在统一顶层更换工况后复算。所有未形成数值证据的单元格标记为待验证。"], ["VALIDATION.md", "docs/conclusions.md", "results/metrics.csv", "results/release_v03_comparison.csv"]);
}

function parseCsv(content) {
  const records = [];
  let record = [], field = "", quoted = false;
  for (let index = 0; index < content.length; index++) {
    const ch = content[index];
    if (ch === '"' && quoted && content[index + 1] === '"') { field += '"'; index++; }
    else if (ch === '"') quoted = !quoted;
    else if (!quoted && (ch === "," || ch === "\n")) {
      record.push(field); field = "";
      if (ch === "\n") { records.push(record); record = []; }
    } else if (ch !== "\r" || quoted) field += ch;
  }
  if (record.length || field) records.push([...record, field]);
  const columns = records.shift();
  return records.filter(row => row.length === columns.length).map(row =>
    Object.fromEntries(columns.map((key, index) => [key, row[index]])));
}

async function readCsv(relative) {
  return parseCsv((await fs.readFile(path.join(root, relative), "utf8")).replace(/^\uFEFF/, ""));
}

for (const [index, page] of deck.slides.items.entries()) {
  const png = await deck.export({ slide: page, format: "png", scale: 1 });
  await fs.writeFile(path.join(draft, `slide-${String(index + 1).padStart(2, "0")}.png`), new Uint8Array(await png.arrayBuffer()));
}
const candidate = path.join(draft, "candidate.pptx");
await (await PresentationFile.exportPptx(deck)).save(candidate);
const finalPath = process.argv[2] ? path.resolve(process.argv[2]) : path.join(root, "docs", "Topology_Comparison_Result.pptx");
await fs.mkdir(path.dirname(finalPath), { recursive: true });
await finalizePresentation({ workspaceDir: root, candidatePath: candidate, finalPath,
  pythonExecutable: python, explicitTotalSlideCount: 15, requiredNativeTableOwnerSlides: tableOwners,
  layoutArgs: ["--expected-slide-size-emu", "12192000,6858000", ...tableOwners.flatMap(page => ["--require-native-table-slide", String(page)])],
  integrityValidatorPath: path.join(helpers, "inspect_presentation_package_integrity.py"),
  layoutValidatorPath: path.join(helpers, "inspect_presentation_layout_geometry.py"),
  fontPolicy: { basis: "design", families: [font] }, verifyArtifactToolImport: true,
  receiptPath: path.join(draft, `${path.basename(finalPath)}.${randomUUID()}.validation.json`) });
