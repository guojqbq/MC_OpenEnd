import fs from 'node:fs/promises';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const modules = process.env.MC_SLIDES_MODULES;
if (!modules) throw new Error('Set MC_SLIDES_MODULES to the bundled Node.js packages directory.');
process.env.RUNTIME_NODE_MODULES ??= modules;
const resolve = createRequire(path.join(path.dirname(modules), 'resolve.cjs'));
const { Presentation, PresentationFile } = await import(pathToFileURL(resolve.resolve('@oai/artifact-tool')).href);
const evidence = path.join(root, 'results', 'four_topology');
const draft = path.join(root, 'results', 'raw', 'four-topology-slides');
await fs.mkdir(draft, { recursive: true });
const deck = Presentation.create({ slideSize: { width: 1280, height: 720 } });
const blue = '#153454';
const quiet = '#43596D';
const pale = '#EDF3F8';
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

function table(s, values, x, y, widths, height) {
  const grid = s.tables.add({ rows: values.length, columns: widths.length, left: x, top: y,
    width: widths.reduce((sum, value) => sum + value, 0), height: height * values.length,
    columnWidths: widths, values });
  grid.styleOptions = { headerRow: false, bandedRows: false, firstColumn: false };
  grid.borders.assign({ style: 'solid', fill: '#CBD7E3', width: 0.7 });
  values.forEach((row, i) => {
    grid.rows[i].height = height;
    row.forEach((_, j) => {
      const cell = grid.getCell(i, j);
      cell.fill = i === 0 ? blue : i % 2 ? pale : '#FFFFFF';
      cell.text.style = { typeface: font, fontSize: '13pt', bold: i === 0,
        color: i === 0 ? '#FFFFFF' : blue, alignment: j === 0 ? 'left' : 'center' };
    });
  });
}

async function csv(name) {
  const [head, ...rows] = (await fs.readFile(path.join(evidence, `${name}.csv`), 'utf8')).trim().split(/\r?\n/);
  const columns = head.split(',');
  return rows.map(line => Object.fromEntries(line.split(',').map((value, index) => [columns[index], value])));
}

const voltage = await csv('case04_minimum');
const cycle = await csv('cycle_energy');
const fixed = topology => voltage.find(row => row.Topology === topology && row.Supply === 'shared' && row.Turns === '1');
const fixedBus = topology => Number(fixed(topology).MinimumBus_V).toFixed(0);
const cycleRounded = cycle.map(row => `${Number(row.Net_kWh_per_100km).toFixed(2)}`);

{
  const s = slide('RM108 四种固定拓扑的转矩与功率',
    '844 V 共母线，0.95 线性调制裕量，735.4 A 桥臂峰值，250 kW 输入预算',
    '来源　Case 01 常参数包络与 R2026a 四 Variant。高电流饱和、退磁及峰值持续时间待验证。',
    ['results/four_topology/case01_envelope.csv', 'results/four_topology/p5_variant_smoke.csv', 'config/assumptions.md']);
  await picture(s, '01_case01_envelope', 53, 173, 795, 365);
  table(s, [['接法', '桥臂', '理想绕组电压比'], ['Y', '3', '0.577'], ['Δ', '3', '1.000'],
    ['OEW S1', '6', '1.000'], ['DTP 每组', '6 合计', '0.577']], 862, 184, [113, 78, 151], 51);
  text(s, 'Connection notes', 'Δ 的线电流为绕组基波电流的 √3 倍。OEW 用双桥配对，DTP 每组仍受星接电压限制。',
    61, 565, 1156, 62, 16);
}

{
  const s = slide('相同控制器资源与最低母线',
    'Case 02 用 60 片同型 SiC；Case 04 逐点匹配 844 V Y 的峰值和持续目标',
    '来源　Case 02 / 04。并联寄生与均流、重绕制造、低压全包络开关级验收待完成。',
    ['results/four_topology/case02_resources.csv', 'results/four_topology/case04_minimum.csv', 'results/four_topology/switching_checks.csv']);
  await picture(s, '02_case02_envelope', 48, 176, 576, 310);
  await picture(s, '05_minimum_bus', 655, 176, 576, 310);
  text(s, 'Fixed winding minima', `固定绕组最低桥端电压　Y ${fixedBus('Y')} V　Δ ${fixedBus('Delta')} V　OEW ${fixedBus('OEW')} V　DTP ${fixedBus('DTP')} V`,
    60, 517, 1150, 42, 16, { bold: true });
  text(s, 'Voltage explanation', 'DTP 半匝数解析值约 422 V。弱磁复跑后，四拓扑低压 4,000 与 10,000 rpm 代表点均通过。',
    60, 566, 1150, 54, 15);
}

{
  const s = slide('同输出工况的损耗与效率差',
    '844 V，7 kHz，2 μs 死区，100 ℃ 绕组电阻，1,826 个共同可行点',
    '来源　Case 03 部分效率与 R2026a 零序波形。铁耗、磁体损耗和产品级热损耗未标定。',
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
    '来源　Case 05 器件与 BOM 敏感性、P10 合成循环。采购成本、寿命及实车循环待验证。',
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
const candidate = path.join(draft, path.basename(file));
await (await PresentationFile.exportPptx(deck)).save(candidate);
await fs.copyFile(candidate, file);
console.log(`PPTX_OK ${file}`);
