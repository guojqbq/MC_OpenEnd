import fs from 'node:fs/promises';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const modules = process.env.MC_SLIDES_MODULES;
const skill = process.env.MC_SLIDES_SKILL_DIR;
const python = process.env.MC_SLIDES_PYTHON;
if (!modules || !skill || !python) throw new Error('Set the three MC_SLIDES runtime variables.');
process.env.RUNTIME_NODE_MODULES ??= modules;
const resolve = createRequire(path.join(path.dirname(modules), 'resolve.cjs'));
const { FileBlob, Presentation, PresentationFile } = await import(pathToFileURL(resolve.resolve('@oai/artifact-tool')).href);
const validators = path.join(skill, 'container_tools');
const { finalizePresentation, makeSpeakerNotesParagraphs } = await import(
  pathToFileURL(path.join(validators, 'artifact_tool_utils.mjs')).href);
const evidence = path.join(root, 'results', 'star_oew');
const deck = Presentation.create({ slideSize: { width: 1280, height: 720 } });
const font = 'Microsoft YaHei';
const navy = '#153454';
const muted = '#475F75';
const teal = '#007A72';
const noLine = { style: 'solid', fill: 'none', width: 0 };

async function csv(file) {
  const lines = (await fs.readFile(path.join(evidence, file), 'utf8')).trim().split(/\r?\n/);
  const columns = lines.shift().split(',');
  return lines.map(line => Object.fromEntries(line.split(',').map((v, i) => [columns[i], v])));
}

function text(slide, name, value, x, y, w, h, size, options = {}) {
  if (['Title', 'Subtitle', 'Panel heading'].includes(name) && /[。.]$/.test(value)) {
    throw new Error(`Unexpected period in ${name}`);
  }
  const shape = slide.shapes.add({ name, geometry: 'textbox',
    position: { left: x, top: y, width: w, height: h }, fill: 'none', line: noLine });
  shape.text = value;
  shape.text.style = { typeface: font, fontSize: `${size}pt`, color: options.color ?? navy,
    bold: options.bold ?? false, italic: options.italic ?? false, verticalAlignment: 'top', insets: 0 };
}

function rule(slide, y) {
  slide.shapes.add({ name: 'Table separator', geometry: 'rect',
    position: { left: 64, top: y, width: 1152, height: 1 }, fill: '#CFDAE6', line: noLine });
}

function page(title, subtitle, footer, cues, sources) {
  const slide = deck.slides.add();
  slide.background.fill = '#FFFFFF';
  text(slide, 'Title', title, 64, 43, 1152, 58, 32, { bold: true });
  text(slide, 'Subtitle', subtitle, 64, 110, 1152, 52, 16, { color: muted });
  text(slide, 'Source', footer, 64, 663, 1140, 29, 10, { color: muted, italic: true });
  slide.speakerNotes.text = makeSpeakerNotesParagraphs({ cues, sources });
  return slide;
}

async function figure(slide, file, x, y, w, h, alt) {
  const bytes = await fs.readFile(path.join(evidence, 'figures', file));
  slide.images.add({ blob: bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength),
    contentType: 'image/png', alt, fit: 'contain', position: { left: x, top: y, width: w, height: h } });
}

const cycle = await csv('cycle_energy.csv');
const switchRows = [...await csv('switching_all.csv'), ...await csv('switching_sensitivity.csv')];
const compensationFile = path.join(evidence, 'switching_compensation.csv');
try {
  await fs.access(compensationFile);
  switchRows.push(...await csv('switching_compensation.csv'));
} catch (err) {
  if (err.code !== 'ENOENT') throw err;
}
const switching = [...new Map(switchRows.map(row => [`${row.Case}/${row.Direction}`, row])).values()];
const bypass = await csv('bypass_checks.csv');
const decisions = await csv('strategy_map.csv');
const optimum = decisions.filter(row => row.TargetMode === '3').length;
const passes = switching.filter(row => row.Pass === '1').length;

const cover = deck.slides.add();
cover.background.fill = '#FFFFFF';
text(cover, 'Project', 'RM108  电驱仿真研究', 74, 126, 1120, 40, 19, { color: teal, bold: true });
text(cover, 'Title', '星接与开绕组\n动态切换及效率优化', 72, 190, 1130, 200, 49, { bold: true });
text(cover, 'Subtitle', 'P13–P20  MATLAB / Simulink R2026a', 76, 420, 1120, 54, 20, { color: muted });
text(cover, 'Date', '2026 年 12 月 7 日', 76, 546, 1120, 40, 16, { italic: true });
cover.speakerNotes.text = makeSpeakerNotesParagraphs({
  cues: ['讨论 844 V 共母线双逆变器能否通过虚拟星点平滑切换，以及其对系统损耗的影响。'],
  sources: ['MC_OpenEnd 验证报告和 MC_RM108_Softswitch 参数快照 e4da21c。'],
});

const s2 = page('低速无死区双向通过，死区下零序电流超限',
  `R2026a 开关级共完成 ${switching.length} 次方向试验，其中 ${passes} 次达到门槛`,
  '来源  R2026a 原始门极与绕组波形。零序峰值验收门槛为 20 A。',
  ['实线表示绕组零序电流和分配系数。两条竖线标出模式切换请求。14 kHz 提高了无死区再生点的通过率，但含死区的 14 kHz 工况仍未通过。'],
  ['results/star_oew/switching_all.csv；switching_sensitivity.csv；raw/motor*.mat。']);
await figure(s2, 'bidirectional_waveforms.png', 64, 169, 1152, 472, '电动双向切换波形，含无死区与 2 μs 死区对比');

const s3 = page('可行域内没有电子星接的最低损耗点',
  `18,000 rpm 以内扫描 ${decisions.length.toLocaleString('en-US')} 个点，优化分配方案获选 ${optimum.toLocaleString('en-US')} 点`,
  '来源  844 V 条件损耗 Map，含导通、开关、绕组铜耗和黏性摩擦。',
  ['上限由两座桥的合成极点范围约束。电子星接还受同步换向造成的零序电流纹波限制。图中获得双桥分配解的区域只比较两个可切换端态。'],
  ['results/star_oew/strategy_map.csv；voltage_allocation_scan.csv；Wolfspeed CAB450M12XM3 Rev. 3。']);
await figure(s3, 'dispatch_and_alpha.png', 57, 177, 1166, 423, '模式选择可行域和最优 INV1 电压分配系数');

const s4 = page('合成循环中，固定 S1 能耗低于电子切换策略',
  '同一 5.281 km 合成轨迹，包含 700 W 车辆辅助功率',
  '来源  循环迹线和条件损耗 Map。动态策略在有效采样点保持开绕组运行。',
  ['固定 S1 和优化分配的差别体现为开关序列改变。当前最小损耗搜索是在指定双桥分配族内，固定 S1 是独立基准。'],
  ['results/star_oew/cycle_energy.csv；cycle_trace.csv；results/four_topology/cycle_trace.csv。']);
text(s4, 'Panel heading', '驱动模式', 64, 191, 530, 35, 20, { bold: true });
text(s4, 'Panel heading', '净能耗  kWh/100 km', 604, 191, 610, 35, 20, { bold: true });
const labels = ['物理星接', '电子等效星接', '固定开绕组 S1', '优化电压分配', '电子切换策略'];
cycle.forEach((row, i) => {
  const y = 250 + 67 * i;
  rule(s4, y - 11);
  const net = Number(row.Net_kWh_per_100km);
  const value = Number.isFinite(net) ? net.toFixed(3) : `${row.InvalidSamples} 个采样点超出有效域`;
  text(s4, 'Mode ' + i, labels[i], 64, y, 530, 41, 22);
  text(s4, 'Energy ' + i, value, 604, y, 612, 41, 22, { bold: true, color: teal });
});

const stationary = bypass.find(row => row.Case === 'stationary');
const s5 = page('机械旁路的低电流动作与带载闭锁',
  '三相独立触点接入浮置星点，动作前检查电压与支路电流',
  '来源  R2026a 理想触点模型。此轮采用同步触点和固定接触电阻。',
  ['停止电流和电压检查只覆盖当前固定仿真工况。旋转负载下的电流转移仍需另外验证。固定四拓扑原始模型与历史结果继续保留。'],
  ['results/star_oew/bypass_checks.csv；results/p12_replay/historical_replay_checks.csv。']);
text(s5, 'Panel heading', '机械旁路验收', 64, 204, 510, 42, 23, { bold: true });
text(s5, 'Mechanical result', stationary.Pass === '1'
  ? '静止零载完成接合和断开。\n2,000 rpm、45 N·m 时保持闭锁。'
  : '静止零载未完成接合。\n2,000 rpm、45 N·m 时保持闭锁。',
  64, 275, 530, 180, 23);
text(s5, 'Panel heading', 'P12 基线复核', 660, 204, 540, 42, 23, { bold: true });
text(s5, 'P12 baseline result', '历史转矩和效率对比逐行一致。\n取消功率预算后，四拓扑共同有效效率点从 1,826 增至 1,980。',
  660, 275, 556, 205, 23);

const staging = await fs.mkdtemp(path.join(root, 'results', 'raw', 'star-oew-deck-'));
const candidate = path.join(staging, 'candidate.pptx');
const finalPath = path.join(staging, 'output', 'RM108_Star_OpenEnd_P13_P20.pptx');
await fs.mkdir(path.dirname(finalPath));
await (await PresentationFile.exportPptx(deck)).save(candidate);
await finalizePresentation({ workspaceDir: staging, candidatePath: candidate, finalPath,
  pythonExecutable: python,
  integrityValidatorPath: path.join(validators, 'inspect_presentation_package_integrity.py'),
  layoutValidatorPath: path.join(validators, 'inspect_presentation_layout_geometry.py'),
  layoutArgs: ['--expected-slide-size-emu', '12192000,6858000', '--cover-role', 'cover'],
  fontPolicy: { basis: 'design', families: [font] }, verifyArtifactToolImport: true,
  receiptPath: path.join(staging, 'validation.json'),
});
const reviewed = await PresentationFile.importPptx(await FileBlob.load(finalPath));
for (const [i, slide] of reviewed.slides.items.entries()) {
  const png = await reviewed.export({ slide, format: 'png', scale: 1 });
  await fs.writeFile(path.join(staging, `slide-${i + 1}.png`), new Uint8Array(await png.arrayBuffer()));
}
await fs.copyFile(finalPath, path.join(root, 'docs', path.basename(finalPath)));
console.log(staging);
