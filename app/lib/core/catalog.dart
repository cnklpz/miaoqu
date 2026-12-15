/// 玩法目录（主人界面展示用）。
class ModeInfo {
  final String id;
  final String name;
  final String desc;
  final bool supportsRemote;

  const ModeInfo(this.id, this.name, this.desc, {this.supportsRemote = false});

  String get cover => 'menu/cover_$id.png';
}

const modeCatalog = <ModeInfo>[
  ModeInfo('mouse', '老鼠', '贴边快跑、急停、钻洞，拍中三次算抓到', supportsRemote: true),
  ModeInfo('fish', '游鱼', '池塘里的鱼群，拍水会惊散', supportsRemote: false),
  ModeInfo('laser', '激光点', '冲刺、抖动、拖尾，每轮结束掉落零食', supportsRemote: true),
  ModeInfo('bug', '虫子', '瓢虫和甲虫爬行，受惊会短飞', supportsRemote: false),
  ModeInfo('butterfly', '蝴蝶', '飘飞后停落扇翅，停落时能抓到', supportsRemote: false),
  ModeInfo('bird', '小鸟', '飞入落地、跳跃啄食，靠近会飞走', supportsRemote: false),
  ModeInfo('feather', '逗猫棒', '弹簧绳上的羽毛自动甩动', supportsRemote: true),
  ModeInfo('yarn', '毛线球', '真实滚动反弹，拍一下就飞出去', supportsRemote: false),
];

ModeInfo? modeById(String id) {
  for (final m in modeCatalog) {
    if (m.id == id) return m;
  }
  return null;
}

const randomModeId = 'random';
