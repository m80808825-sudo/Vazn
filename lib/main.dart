import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(MaterialApp(
      title: 'Vazn',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.teal),
      darkTheme: ThemeData(colorSchemeSeed: Colors.teal, brightness: Brightness.dark),
      home: const Home(),
    ));

String day([int ago = 0]) {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day - ago).toIso8601String().substring(0, 10);
}

double? num_(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

const habits = ['30 daqiqa yurish', 'Sabzavot yeyish', 'Shirin ichimliksiz kun', '7–9 soat uyqu'];
const plans = {
  'Boshlang‘ich': ['Tez yurish 20 daqiqa', 'O‘tirib-turish 2×10', 'Devorga tayanib qo‘l bukish 2×10'],
  'O‘rta': ['Yurish va yugurish 25 daqiqa', 'O‘tirib-turish 3×15', 'Planka 3×30 soniya'],
  'Kuchli': ['Yugurish 30 daqiqa', 'Oldinga qadam tashlash 3×12', 'Qo‘l bukish 3×12', 'Planka 3×60 soniya'],
};

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  SharedPreferences? prefs;
  Map<String, dynamic> d = {};
  int tab = 0, range = 30;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => setState(() {
          prefs = p;
          d = jsonDecode(p.getString('data') ?? '{}');
        }));
  }

  Map<String, dynamic> m(String k) => d.putIfAbsent(k, () => <String, dynamic>{});
  List<dynamic> l(String k) => d.putIfAbsent(k, () => <dynamic>[]);

  void change(VoidCallback f) {
    setState(f);
    prefs!.setString('data', jsonEncode(d));
  }

  void say(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<List<String>?> ask(String title, List<String> labels) {
    final c = labels.map((_) => TextEditingController()).toList();
    return showDialog<List<String>>(
      context: context,
      builder: (x) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < labels.length; i++)
              TextField(controller: c[i], decoration: InputDecoration(labelText: labels[i])),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(x), child: const Text('Bekor qilish')),
          FilledButton(
              onPressed: () => Navigator.pop(x, c.map((e) => e.text.trim()).toList()),
              child: const Text('Saqlash')),
        ],
      ),
    );
  }

  Widget title(String s) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(s, style: Theme.of(context).textTheme.titleLarge));

  Widget stat(String a, String b) => Card(child: ListTile(title: Text(a), trailing: Text(b, style: const TextStyle(fontSize: 20))));

  Widget entry(String key, Map e, String text) => ListTile(
        title: Text(text),
        subtitle: Text(e['date']),
        trailing: IconButton(icon: const Icon(Icons.delete), onPressed: () => change(() => l(key).remove(e))),
      );

  List<Widget> weightPage() {
    final log = m('log');
    final keys = log.keys.toList()..sort();
    final v = keys.map((k) => (log[k] as num).toDouble()).toList();
    final h = m('me')['height'] as num?, goal = m('me')['goal'] as num?;
    final last = v.isEmpty ? null : v.last;
    final recent = keys.where((k) => k.compareTo(day(range)) > 0).map((k) => (log[k] as num).toDouble()).toList();
    final week = keys.where((k) => k.compareTo(day(7)) > 0).map((k) => (log[k] as num).toDouble()).toList();
    var progress = 0.0;
    if (last != null && goal != null) {
      progress = last <= goal ? 1 : ((v.first - last) / (v.first - goal)).clamp(0.0, 1.0);
      if (progress.isNaN) progress = 0;
    }
    return [
      stat('Hozirgi vazn', last == null ? '—' : '$last kg'),
      stat('Umumiy o‘zgarish', last == null ? '—' : '${(last - v.first).toStringAsFixed(1)} kg'),
      stat('7 kunlik o‘rtacha', week.isEmpty ? '—' : '${(week.reduce((a, b) => a + b) / week.length).toStringAsFixed(1)} kg'),
      stat('TVI', last == null || h == null ? '—' : (last / pow(h / 100, 2)).toStringAsFixed(1)),
      title(goal == null ? 'Maqsadni Profilda belgilang' : 'Maqsad: $goal kg'),
      LinearProgressIndicator(value: progress, minHeight: 12),
      title('Grafik (kunlar)'),
      SegmentedButton<int>(
        segments: [for (final r in [7, 30, 90]) ButtonSegment(value: r, label: Text('$r'))],
        selected: {range},
        onSelectionChanged: (s) => setState(() => range = s.first),
      ),
      SizedBox(height: 200, child: CustomPaint(painter: Chart(recent, Theme.of(context).colorScheme.primary))),
      FilledButton(
        onPressed: () async {
          final r = await ask('Bugungi vazn', ['Vazn, kg']);
          if (r == null) return;
          final x = num_(r[0]);
          if (x == null || x < 30 || x > 300) return say('30 dan 300 gacha son kiriting');
          change(() => log[day()] = x);
        },
        child: const Text('Vazn kiritish'),
      ),
    ];
  }

  List<Widget> foodPage() {
    final food = l('food');
    final total = food.where((e) => e['date'] == day()).fold<double>(0, (a, e) => a + e['kcal']);
    return [
      stat('Bugun yozilgan', '${total.round()} kkal'),
      FilledButton(
        onPressed: () async {
          final r = await ask('Ovqat qo‘shish', ['Nima yedingiz?', 'Kkal (ixtiyoriy)']);
          if (r == null || r[0].isEmpty) return;
          change(() => food.add({'date': day(), 'name': r[0], 'kcal': max(0.0, num_(r[1]) ?? 0)}));
        },
        child: const Text('Ovqat qo‘shish'),
      ),
      for (final e in food.reversed.take(20)) entry('food', e, '${e['name']} (${e['kcal'].round()} kkal)'),
    ];
  }

  List<Widget> gymPage() {
    final gym = l('gym');
    return [
      for (final p in plans.entries)
        Card(
          child: ExpansionTile(title: Text(p.key), children: [
            for (final s in p.value) ListTile(dense: true, title: Text(s)),
            TextButton(
                onPressed: () => change(() => gym.add({'date': day(), 'name': p.key})),
                child: const Text('Bugun bajardim')),
          ]),
        ),
      title('Mashqlar tarixi'),
      for (final e in gym.reversed.take(20)) entry('gym', e, e['name']),
    ];
  }

  List<Widget> dayPage() {
    final water = m('water'), done = m('done');
    final today = List<String>.from(done[day()] ?? []);
    bool full(int i) => habits.every((done[day(i)] ?? []).contains);
    var streak = full(0) ? 1 : 0;
    for (var i = 1; full(i); i++) {
      streak++;
    }
    final glasses = (water[day()] ?? 0) as int;
    return [
      stat('Suv', '$glasses stakan'),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        OutlinedButton(onPressed: () => change(() => water[day()] = max(0, glasses - 1)), child: const Text('− 1')),
        FilledButton(onPressed: () => change(() => water[day()] = glasses + 1), child: const Text('+ 1')),
      ]),
      title('Odatlar (ketma-ket: $streak kun)'),
      for (final h in habits)
        CheckboxListTile(
          title: Text(h),
          value: today.contains(h),
          onChanged: (x) => change(() {
            if (x!) {
              today.add(h);
            } else {
              today.remove(h);
            }
            done[day()] = today;
          }),
        ),
    ];
  }

  List<Widget> mePage() {
    final me = m('me');
    return [
      stat('Bo‘y', '${me['height'] ?? '—'} sm'),
      stat('Maqsad', '${me['goal'] ?? '—'} kg'),
      FilledButton(
        onPressed: () async {
          final r = await ask('Profil', ['Bo‘y, sm', 'Maqsad vazn, kg']);
          if (r == null) return;
          final h = num_(r[0]), g = num_(r[1]);
          if (h == null || g == null || h < 120 || h > 230 || g > 300) return say('Qiymatlarni tekshiring');
          final low = 18.5 * pow(h / 100, 2);
          if (g < low) return say('Sog‘lom chegara: kamida ${low.ceil()} kg');
          change(() {
            me['height'] = h;
            me['goal'] = g;
          });
        },
        child: const Text('Tahrirlash'),
      ),
      const Padding(
        padding: EdgeInsets.only(top: 20),
        child: Text('TVI kattalar uchun taxminiy ko‘rsatkich. Kasalligingiz bo‘lsa, homilador yoki emizikli bo‘lsangiz, avval shifokor bilan maslahatlashing.'),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (prefs == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final pages = [weightPage, foodPage, gymPage, dayPage, mePage];
    const names = ['Vazn', 'Ovqat', 'Mashq', 'Bugun', 'Profil'];
    const icons = [Icons.monitor_weight, Icons.restaurant, Icons.fitness_center, Icons.check_circle, Icons.person];
    return Scaffold(
      appBar: AppBar(title: Text(names[tab])),
      body: ListView(key: ValueKey(tab), padding: const EdgeInsets.all(16), children: pages[tab]()),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [for (var i = 0; i < 5; i++) NavigationDestination(icon: Icon(icons[i]), label: names[i])],
      ),
    );
  }
}

class Chart extends CustomPainter {
  Chart(this.v, this.color);
  final List<double> v;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (v.isEmpty) return;
    final lo = v.reduce(min) - 1, hi = v.reduce(max) + 1;
    final line = Paint()
      ..color = color
      ..strokeWidth = 3;
    Offset? prev;
    for (var i = 0; i < v.length; i++) {
      final p = Offset(
        v.length == 1 ? size.width / 2 : 8 + i * (size.width - 16) / (v.length - 1),
        size.height - (v[i] - lo) / (hi - lo) * size.height,
      );
      if (prev != null) canvas.drawLine(prev, p, line);
      canvas.drawCircle(p, 4, line);
      prev = p;
    }
  }

  @override
  bool shouldRepaint(Chart old) => true;
}
