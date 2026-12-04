import fs from 'node:fs/promises';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const modules = process.env.MC_SLIDES_MODULES;
const skillDir = process.env.MC_SLIDES_SKILL_DIR;
const python = process.env.MC_SLIDES_PYTHON;
if (!modules || !skillDir || !python) {
  throw new Error('Set MC_SLIDES_MODULES, MC_SLIDES_SKILL_DIR and MC_SLIDES_PYTHON to the bundled presentation runtime paths.');
}
process.env.RUNTIME_NODE_MODULES ??= modules;
const resolve = createRequire(path.join(path.dirname(modules), 'resolve.cjs'));
const { Presentation, PresentationFile } = await import(pathToFileURL(resolve.resolve('@oai/artifact-tool')).href);
const validators = path.join(skillDir, 'container_tools');
const { finalizePresentation, makeSpeakerNotesParagraphs } = await import(
  pathToFileURL(path.join(validators, 'artifact_tool_utils.mjs')).href,
);
const evidence = path.join(root, 'results', 'four_topology');
const draft = path.join(root, 'results', 'raw', 'four-topology-slides');
await fs.mkdir(draft, { recursive: true });
const deck = Presentation.create({ slideSize: { width: 1280, height: 720 } });
const blue = '#153454';
const quiet = '#43596D';
const font = 'Microsoft YaHei';
const invisible = { style: 'solid', fill: 'none', width: 0 };
const topologies = ['Y', 'Delta', 'OEW', 'DTP'];
const labels = ['Y', 'Δ', 'OEW', 'DTP'];

function text(slide, name, value, x, y, w, h, size, options = {}) {
  const shape = slide.shapes.add({ name, geometry: 'textbox',
    position: { left: x, top: y, width: w, height: h }, line: invisible, fill: 'none' });
  shape.text = value;
  shape.text.style = { typeface: font, fontSize: `${size}pt`, color: options.color ?? blue,
    bold: options.bold ?? false, wrap: 'square', verticalAlignment: 'top', insets: 0 };
}

function slide(title, conditions, footer, sources) {
  const s = deck.slides.add();
  s.background.fill = '#FFFFFF';
  text(s, 'Title', title, 56, 39, 1170, 62, 31, { bold: true });
  text(s, 'Conditions', conditions, 57, 111, 1155, 55, 15, { color: quiet });
  s.shapes.add({ name: 'Footer Rule', geometry: 'rect',
    position: { left: 56, top: 652, width: 1168, height: 1 }, fill: '#CBD7E3', line: invisible });
  text(s, 'Source and limitations', footer, 56, 664, 1137, 38, 10, { color: quiet });
  text(s, 'Page', String(deck.slides.items.length), 1210, 664, 25, 28, 11, { color: quiet });
  s.speakerNotes.text = sources.join('\n');
  return s;
}

async function picture(s, name, x, y, w, h) {
  const bytes = await fs.readFile(path.join(evidence, 'figures', `${name}.png`));
  s.images.add({ blob: bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength),
    contentType: 'image/png', alt: name, fit: 'contain', position: { left: x, top: y, width: w, height: h } });
}

async function csv(name) {
  const [head, ...rows] = (await fs.readFile(path.join(evidence, `${name}.csv`), 'utf8')).trim().split(/\r?\n/);
  const columns = head.split(',');
  return rows.map(line => Object.fromEntries(line.split(',').map((value, index) => [columns[index], value])));
}

const reference = await csv('p12_reference_envelope');
const envelopeSummary = await csv('p12_reference_summary');
const envelope = reference.filter(row => row.Scenario === 'case01_reference');
const applicationCap = '549.396';
const commonLimits = row => row.Scenario === 'case01_reference' && row.ApplicationTorqueCap_Nm === applicationCap;
const traceStyles = [
  { topology: 'Y', name: 'Y', color: '#2265AD', line: 'solid' },
  { topology: 'Delta', name: 'Δ', color: '#AE570C', line: 'dashed' },
  { topology: 'OEW', name: 'OEW S1', color: '#087C67', line: 'solid' },
  { topology: 'DTP', name: 'DTP', color: '#8373A5', line: 'dashed' },
];

function trace(budget, topology) {
  const samples = envelope.filter(row => commonLimits(row) && row.MotorInputBudget_kW === budget && row.Topology === topology);
  if (samples.length !== 181 || samples.some((row, index) => Number(row.Speed_rpm) !== index * 100 || row.Feasible !== '1')) {
    throw new Error(`Incomplete shared-bus Case 01 envelope for ${topology} at ${budget} kW.`);
  }
  return samples;
}

function envelopeChart(slide, title, field, budget, left, top, max, majorUnit, scenario = 'case01_reference', height = 184) {
  const axisStyle = { typeface: font, fontSize: '10pt', fill: quiet };
  const series = traceStyles.map(style => {
    const samples = scenario === 'case01_reference' ? trace(budget, style.topology) : reference.filter(row => row.Scenario === scenario && row.Topology === style.topology && row.Turns === '1');
    if (samples.length !== 181) throw new Error(`Incomplete ${scenario} ${style.topology}`);
    return { name: style.name, xValues: samples.map(row => Number(row.Speed_rpm) / 1000),
      values: samples.map(row => Number(row[field])), marker: { symbol: 'none' },
      line: { style: style.line, fill: style.color, width: 2.5 } };
  });
  return slide.charts.add('scatter', {
    title, titleTextStyle: { typeface: font, fontSize: '11pt', fill: blue, bold: true },
    position: { left, top, width: 560, height }, series, scatterOptions: { style: 'line' },
    hasLegend: false, chartLine: invisible,
    xAxis: { min: 0, max: 18, majorUnit: 3, textStyle: axisStyle, numberFormatCode: '0' },
    yAxis: { min: 0, max, majorUnit, textStyle: axisStyle, numberFormatCode: '0',
      majorGridlines: { style: 'solid', fill: '#E1E8EF', width: 0.65 } },
  });
}

const voltage = await csv('case04_minimum');
const p12Voltage = await csv('p12_voltage_reference_summary');
const p12Bus = topology => Number(p12Voltage.find(row => row.ResourceCase === 'six_leg_platform' && row.Topology === topology && row.Turns === '1' && row.Feasible === '1').MinimumBus_V).toFixed(0);
const cycle = await csv('cycle_energy');
const fixed = topology => voltage.find(row => row.Topology === topology && row.Supply === 'shared' && row.Turns === '1');
const fixedBus = topology => Number(fixed(topology).MinimumBus_V).toFixed(0);
const cycleRounded = cycle.map(row => `${Number(row.Net_kWh_per_100km).toFixed(2)}`);

{
  const s = slide('RM108 四种固定拓扑的转矩与功率',
    '两组均采用 844 V 共母线、0.95 调制系数、735.4 A 桥臂峰值和 549.396 N·m 应用转矩上限',
    '来源　P12 独立常参数 dq 解析包络（非开关仿真）。横轴为转速（千 rpm）。高电流饱和、退磁及峰值持续时间待验证。',
    []);
  text(s, 'Panel heading', '解除电机侧输入限额（主对比）', 61, 157, 460, 31, 16, { bold: true });
  text(s, 'Panel heading', '250 kW 电机侧输入限额', 658, 157, 365, 31, 16, { bold: true });
  for (const [index, style] of traceStyles.entries()) {
    const left = [855, 934, 1008, 1110][index];
    s.shapes.add({ name: `Legend line ${style.name}`, geometry: 'line',
      position: { left, top: 170, width: 21, height: 0 }, line: { style: style.line, fill: style.color, width: 2.5 } });
    text(s, `Legend ${style.name}`, style.name, left + 27, 161, 70, 23, 10.5, { color: quiet });
  }
  envelopeChart(s, '轴端转矩（N·m）', 'ShaftTorque_Nm', 'Inf', 56, 191, 600, 150);
  envelopeChart(s, '轴端转矩（N·m）', 'ShaftTorque_Nm', '250', 653, 191, 600, 150);
  envelopeChart(s, '轴端功率（kW）', 'ShaftPower_kW', 'Inf', 56, 375, 650, 150);
  envelopeChart(s, '轴端功率（kW）', 'ShaftPower_kW', '250', 653, 375, 650, 150);
  const cappedPeaks = envelopeSummary.filter(row => commonLimits(row) && row.MotorInputBudget_kW === '250')
    .map(row => Number(row.PeakPower_kW));
  const highSpeedTorque = traceStyles.map(style => Number(trace('Inf', style.topology)[100].ShaftTorque_Nm).toFixed(0));
  text(s, 'Input budget consequence',
    `250 kW 限额下，峰值轴功率集中在 ${Math.min(...cappedPeaks).toFixed(1)}–${Math.max(...cappedPeaks).toFixed(1)} kW。`,
    61, 570, 585, 32, 15, { bold: true });
  text(s, 'Coincident curves', 'Y 与 DTP 的等效绕组电压和铜耗电流限值相同。',
    658, 573, 556, 29, 13.5);
  text(s, 'High speed comparison',
    `解除限额后，10,000 rpm 轴端转矩（N·m）　Y ${highSpeedTorque[0]}　Δ ${highSpeedTorque[1]}　OEW S1 ${highSpeedTorque[2]}　DTP ${highSpeedTorque[3]}`,
    61, 608, 1160, 29, 14);
  s.speakerNotes.text = makeSpeakerNotesParagraphs({
    cues: ['低速时应用转矩上限把曲线压在同一平台，高速时 250 kW 共用直流输入预算压缩了拓扑差异。',
      'Y 和 DTP 的绕组电压上限与等效铜耗电流上限在此模型中相同，因此逐点共线。Y 和 Δ 各有 3 个桥臂，OEW 和 DTP 各有 6 个。Δ 的线电流为绕组电流的 √3 倍。Δ 和 OEW S1 的理想绕组电压比为 1，Y 与 DTP 每组为 1/√3。',
      '左栏保留 549.396 N·m 应用转矩上限，仅解除电机侧输入功率限额。曲线来自 P12 独立 dq 数值计算，不是 R2026a 开关仿真。'],
    sources: ['results/four_topology/p12_reference_envelope.csv，181 个转速采样点，S1 共母线。',
      'results/four_topology/p12_reference_summary.csv，峰值轴功率与 10,000 rpm 转矩。', 'config/assumptions.md'],
  });
}

{
  const s = slide('相同控制器资源与最低母线',
    'Case 02 同六桥臂、无电机侧输入限额、应用转矩上限；Case 04 仍为历史受限目标',
    '来源　P12 独立解析 Case 02 及新峰值目标母线匹配；右图为历史 Case 04。高电流开关级待验证。',
    ['results/four_topology/case02_resources.csv', 'results/four_topology/p12_voltage_reference_summary.csv', 'results/four_topology/case04_minimum.csv', 'results/four_topology/switching_checks.csv']);
  envelopeChart(s, 'Case 02 轴端转矩（N·m）', 'ShaftTorque_Nm', 'Inf', 56, 176, 600, 150, 'case02_reference', 160);
  envelopeChart(s, 'Case 02 轴端功率（kW）', 'ShaftPower_kW', 'Inf', 56, 342, 650, 150, 'case02_reference', 160);
  await picture(s, '05_minimum_bus', 655, 176, 576, 310);
  text(s, 'Fixed winding minima', `P12 新峰值目标固定匝数最低桥端电压　Y ${p12Bus('Y')} V　Δ ${p12Bus('Delta')} V　OEW ${p12Bus('OEW')} V　DTP ${p12Bus('DTP')} V`,
    60, 517, 1150, 42, 16, { bold: true });
  text(s, 'Voltage explanation', '右图为历史受限目标。新目标匹配未施加电池电流、持续能力及完整热约束，不能直接替换旧成本结论。',
    60, 566, 1150, 54, 15);
}

{
  const s = slide('同输出工况的损耗与效率差',
    '844 V，7 kHz，2 μs 死区，100 ℃ 绕组电阻，1,826 个共同可行点',
    '来源　历史 Case 03 部分效率与 R2026a 零序波形；未重算新性能域。铁耗、磁体损耗和产品级热损耗未标定。',
    ['results/four_topology/case03_efficiency_map.csv', 'results/four_topology/switch_event_losses.csv',
      'https://assets.wolfspeed.com/uploads/2024/01/Wolfspeed_CAB450M12XM3_data_sheet.pdf']);
  await picture(s, '03_loss_breakdown', 49, 173, 574, 310);
  await picture(s, '04_efficiency_delta_map', 651, 173, 574, 310);
  text(s, 'Measured controls', '原 844 V 轻载仿真中，OEW 电流零序 RMS 由 S0 的 37.12 A 降到 S1 的 1.13 A。',
    61, 518, 1152, 41, 16, { bold: true });
  text(s, 'Switching boundary', '死区和驻留不足会改变零序抑制效果。S2 增加零序反馈，需同时核查电压裕量、开关能量和速度跟踪。',
    61, 565, 1157, 57, 15);
}

{
  const s = slide('同性能成本、效率与电压取舍',
    'BOM 以可匹配目标包络的 844 V / 1200 V Y 方案归一为 100',
    '来源　历史 Case 05 BOM 敏感性与 P10 合成循环；未匹配 P12 新目标。采购成本、寿命及实车循环待验证。',
    ['results/four_topology/case05_pareto.csv', 'results/four_topology/case05_y_reference.csv',
      'results/four_topology/cycle_energy.csv', 'config/device_library.csv']);
  await picture(s, '07_bom_sensitivity', 49, 174, 574, 306);
  await picture(s, '08_pareto', 651, 174, 574, 306);
  text(s, 'Synthetic cycle', `合成循环净能耗（kWh/100 km）　${topologies.map((_, i) => `${labels[i]} ${cycleRounded[i]}`).join('　')}`,
    61, 516, 1156, 41, 16, { bold: true });
  text(s, 'Decision conditions', '继续核查 Δ 的器件并联与线电流、OEW 的配对 PWM 与供电增流，以及 DTP 的重绕可制造性。',
    61, 565, 1152, 56, 15);
}

if (deck.slides.items.length !== 4) throw new Error('Expected exactly four slides.');
for (const [index, page] of deck.slides.items.entries()) {
  const png = await deck.export({ slide: page, format: 'png', scale: 1 });
  await fs.writeFile(path.join(draft, `slide-${index + 1}.png`), new Uint8Array(await png.arrayBuffer()));
}
const file = path.join(root, 'docs', 'Topology_Comparison_P5_P11.pptx');
const runDir = await fs.mkdtemp(path.join(draft, 'case01-'));
const candidate = path.join(runDir, 'candidate.pptx');
const output = path.join(runDir, 'output');
await fs.mkdir(output);
const finalPath = path.join(output, path.basename(file));
await (await PresentationFile.exportPptx(deck)).save(candidate);
const chartSources = Object.fromEntries([
  ['轴端转矩（N·m）', 'Inf'], ['轴端转矩（N·m）', '250 kW'],
  ['轴端功率（kW）', 'Inf'], ['轴端功率（kW）', '250 kW'],
  ['Case 02 轴端转矩（N·m）', 'Inf'], ['Case 02 轴端功率（kW）', 'Inf'],
].map(([metric, budget], index) => [`ppt/slides/charts/chart${index + 1}.xml`,
  `results/four_topology/p12_reference_envelope.csv. ${metric}, MotorInputBudget=${budget}, application cap 549.396 N·m, shared 844 V. X axis: krpm.`]));
await finalizePresentation({ workspaceDir: draft, candidatePath: candidate, finalPath,
  pythonExecutable: python,
  sourcePresentationPath: file,
  integrityValidatorPath: path.join(validators, 'inspect_presentation_package_integrity.py'),
  layoutValidatorPath: path.join(validators, 'inspect_presentation_layout_geometry.py'),
  layoutArgs: ['--expected-slide-size-emu', '12192000,6858000', '--cover-role', 'explicit_hybrid', '--allow-cover-chart'],
  coverExhibitRequestQuote: '这外特性怎么是一样的',
  explicitTotalSlideCount: 4, requiredNativeChartOwnerSlides: [1, 2],
  fontPolicy: { basis: 'design', families: [font] },
  materializeLiteralChartWorkbooks: true, chartSources,
  verifyArtifactToolImport: true, receiptPath: path.join(runDir, 'validation.json'),
});
await fs.copyFile(finalPath, file);
console.log(`PPTX_OK ${file}`);
