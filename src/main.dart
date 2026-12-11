import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

const scriptUrl = 'https://script.google.com/macros/s/AKfycbyJbM0DXiHeKQsqLgOmfntBOo5v1yhfHnNKmuPiYWqowoQ2ci5pkQ-Kb2aY0oKYsIijSg/exec';

void main() => runApp(const MaterialApp(title: 'Parcels', home: ListPage()));

class ListPage extends StatefulWidget {
  const ListPage({super.key});
  @override
  State<ListPage> createState() => _ListPageState();
}

class _ListPageState extends State<ListPage> {
  List<Map<String, dynamic>> all = [];
  String q = '';
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final r = await http.get(Uri.parse(scriptUrl));
      all = List<Map<String, dynamic>>.from(jsonDecode(r.body));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Load failed: $e')));
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> open([Map<String, dynamic>? p]) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => FormPage(p)));
    load();
  }

  @override
  Widget build(BuildContext context) {
    final s = q.toLowerCase();
    final list = all.where((p) => ['VL', 'Name', 'Address', 'Phone'].any((k) => '${p[k]}'.toLowerCase().contains(s))).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Parcels'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search name / address / VL / phone', border: OutlineInputBorder()),
            onChanged: (v) => setState(() => q = v),
          ),
        ),
        if (loading) const LinearProgressIndicator(),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) {
              final p = list[i];
              return ListTile(
                title: Text('${p['Name']}'),
                subtitle: Text('${p['Address']}\n${p['VL']}  ${p['Phone']}'),
                isThreeLine: true,
                onTap: () => open(p),
                trailing: IconButton(
                  icon: const Icon(Icons.call, color: Colors.green),
                  onPressed: () => launchUrl(Uri.parse('tel:${p['Phone']}')),
                ),
              );
            },
          ),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => open(), icon: const Icon(Icons.camera_alt), label: const Text('Add parcel')),
    );
  }
}

class FormPage extends StatefulWidget {
  final Map<String, dynamic>? p;
  const FormPage(this.p, {super.key});
  @override
  State<FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<FormPage> {
  final keys = ['VL', 'Name', 'Address', 'Phone', 'Lat', 'Lng'];
  late final Map<String, TextEditingController> c = {for (final k in keys) k: TextEditingController()};
  bool busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.p != null) {
      for (final k in keys) c[k]!.text = '${widget.p![k] ?? ''}';
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => scan());
    }
  }

  void note(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> gps() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      final pos = await Geolocator.getCurrentPosition();
      c['Lat']!.text = pos.latitude.toStringAsFixed(6);
      c['Lng']!.text = pos.longitude.toStringAsFixed(6);
    } catch (e) {
      if (mounted) note('Location failed');
    }
  }

  Future<void> scan() async {
    final x = await ImagePicker().pickImage(source: ImageSource.camera);
    if (x == null) return;
    setState(() => busy = true);
    final g = gps();
    final rec = TextRecognizer();
    final res = await rec.recognizeText(InputImage.fromFilePath(x.path));
    rec.close();
    parse(res.text);
    await g;
    if (mounted) setState(() => busy = false);
  }

  void parse(String text) {
    final vl = RegExp(r'VL[A-Z0-9]{6,}', caseSensitive: false).firstMatch(text)?.group(0) ?? '';
    final pre = RegExp(r'^(ship to|deliver to|to|name|address)\s*[:\-]\s*', caseSensitive: false);
    final lines = text
        .split('\n')
        .map((e) => e.trim().replaceFirst(pre, ''))
        .where((e) => e.isNotEmpty && !e.toUpperCase().contains('VL'))
        .toList();
    c['VL']!.text = vl.toUpperCase();
    c['Name']!.text = lines.isNotEmpty ? lines.first : '';
    c['Address']!.text = lines.skip(1).join(', ');
  }

  Future<void> save() async {
    if (c['VL']!.text.trim().isEmpty) return note('VL number required');
    setState(() => busy = true);
    try {
      final r = await http.post(Uri.parse(scriptUrl), body: jsonEncode({for (final e in c.entries) e.key: e.value.text.trim()}));
      if (r.statusCode == 200 || r.statusCode == 302) {
        if (mounted) Navigator.pop(context);
        return;
      }
      note('Save failed ${r.statusCode}');
    } catch (e) {
      note('Save failed: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  Widget field(String k, String label, {TextInputType? t, int lines = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(controller: c[k], keyboardType: t, maxLines: lines, decoration: InputDecoration(labelText: label, border: const OutlineInputBorder())),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.p == null ? 'Add parcel' : 'Edit parcel'), actions: [
        IconButton(onPressed: scan, icon: const Icon(Icons.camera_alt)),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (busy) const LinearProgressIndicator(),
        field('VL', 'VL number'),
        field('Name', 'Name'),
        field('Address', 'Address', lines: 3),
        field('Phone', 'Phone', t: TextInputType.phone),
        Row(children: [
          Expanded(child: field('Lat', 'Latitude', t: TextInputType.number)),
          const SizedBox(width: 8),
          Expanded(child: field('Lng', 'Longitude', t: TextInputType.number)),
        ]),
        OutlinedButton.icon(onPressed: gps, icon: const Icon(Icons.my_location), label: const Text('Use current location')),
        const SizedBox(height: 12),
        FilledButton(onPressed: busy ? null : save, child: const Text('Save')),
      ]),
    );
  }
}
