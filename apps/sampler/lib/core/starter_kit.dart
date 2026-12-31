/// Starter patch layout used by the Phase 0 engine and the UI labels.
/// It is an original Noel performance kit built from the bundled Christmas pack.
class PadInfo {
  const PadInfo(this.number, this.sampleId, this.name);

  final int number;
  final int sampleId;
  final String name;
}

const List<String> groupKeys = ['A', 'B', 'C', 'D'];

const List<String> groupTitles = [
  'DRUMS',
  'LOW / STABS',
  'INSTRUMENTS',
  'KITS / FOLEY',
];

const List<List<PadInfo>> starterKit = [
  [
    PadInfo(1, 1, 'HOLLY KIK'),
    PadInfo(2, 2, 'SLEIGH KIK'),
    PadInfo(3, 3, 'FROST KIK'),
    PadInfo(4, 8, 'BELL KIK'),
    PadInfo(5, 11, 'CRACKER SNARE'),
    PadInfo(6, 12, 'GIFT SNARE'),
    PadInfo(7, 14, 'JINGLE SNARE'),
    PadInfo(8, 21, 'SNOW CLAP'),
    PadInfo(9, 26, 'SLEIGH BELL'),
    PadInfo(10, 39, 'JINGLE HAT'),
    PadInfo(11, 27, 'SLEIGH BELL A'),
    PadInfo(12, 51, 'BELL TOM A'),
  ],
  [
    PadInfo(1, 127, 'BASS BELL'),
    PadInfo(2, 124, 'ACCORDION'),
    PadInfo(3, 126, 'CHOIR PAD'),
    PadInfo(4, 53, 'BELL TOM C'),
    PadInfo(5, 128, 'BELL HIT'),
    PadInfo(6, 129, 'BELL STAB'),
    PadInfo(7, 136, 'WISH STAB'),
    PadInfo(8, 137, 'FROST STAB'),
    PadInfo(9, 154, 'FESTIVE STAB'),
    PadInfo(10, 155, 'YULE STAB'),
    PadInfo(11, 130, 'HO HO HO'),
    PadInfo(12, 133, 'JINGLE HIT'),
  ],
  [
    PadInfo(1, 115, 'CELESTA'),
    PadInfo(2, 116, 'MUSIC BOX'),
    PadInfo(3, 117, 'TUBULAR BELL'),
    PadInfo(4, 119, 'GLOCKENSPIEL'),
    PadInfo(5, 120, 'HAND BELLS'),
    PadInfo(6, 121, 'CAROL CHOIR'),
    PadInfo(7, 123, 'TOY PIANO'),
    PadInfo(8, 122, 'CHURCH BELL'),
    PadInfo(9, 118, 'SLEIGH BELLS'),
    PadInfo(10, 112, 'NORTH PHR A'),
    PadInfo(11, 125, 'HARP'),
    PadInfo(12, 87, 'STAR PHR A'),
  ],
  [
    PadInfo(1, 1001, 'NOEL KIT 001'),
    PadInfo(2, 1002, 'NOEL KIT 002'),
    PadInfo(3, 1003, 'NOEL KIT 003'),
    PadInfo(4, 1004, 'NOEL KIT 004'),
    PadInfo(5, 1005, 'NOEL KIT 005'),
    PadInfo(6, 166, 'SLEIGH BELLS RUN'),
    PadInfo(7, 178, 'FEAST TABLE'),
    PadInfo(8, 180, 'PARTY CROWD'),
    PadInfo(9, 196, 'CRACKER A'),
    PadInfo(10, 203, 'SANTA LAUGH'),
    PadInfo(11, 208, 'STAR TWINKLE'),
    PadInfo(12, 220, 'FINAL BELL'),
  ],
];
