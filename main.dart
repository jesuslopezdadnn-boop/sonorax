import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';

const appName = 'SonoraX';
const apiKey = String.fromEnvironment('AUDIUS_KEY');
const base = 'https://api.audius.co/v1';
const accent = Color(0xFFFF8A3D);

void main() => runApp(MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: accent,
        scaffoldBackgroundColor: const Color(0xFF121212),
      ),
      home: const HomePage(),
    ));

class Track {
  Track(this.id, this.title, this.artist, this.art);
  final String id, title, artist;
  final String? art;

  factory Track.fromJson(Map<String, dynamic> j) => Track(
        j['id'] as String,
        j['title'] as String? ?? 'Sin título',
        j['user']?['name'] as String? ?? 'Desconocido',
        j['artwork']?['150x150'] as String?,
      );
}

class Artist {
  Artist(this.id, this.name);
  final String id, name;
}

Future<List<dynamic>> getData(String path, [Map<String, String> q = const {}]) async {
  final uri = Uri.parse('$base$path')
      .replace(queryParameters: {...q, 'app_name': appName});
  final res = await http.get(uri,
      headers: apiKey.isEmpty ? null : {'x-api-key': apiKey});
  if (res.statusCode != 200) throw Exception('Error ${res.statusCode}');
  return jsonDecode(utf8.decode(res.bodyBytes))['data'] as List;
}

Future<List<Track>> getTracks(String path, [Map<String, String> q = const {}]) async =>
    (await getData(path, q))
        .where((j) => j['is_streamable'] != false)
        .map((j) => Track.fromJson(j as Map<String, dynamic>))
        .toList();

Future<List<Artist>> searchArtists(String query) async =>
    (await getData('/users/search', {'query': query}))
        .map((j) => Artist(j['id'] as String, j['name'] as String? ?? ''))
        .toList();

Widget cover(Track t) {
  const empty = SizedBox(width: 52, height: 52, child: Icon(Icons.music_note));
  if (t.art == null) return empty;
  return ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: Image.network(t.art!,
        width: 52, height: 52, fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => empty),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final player = AudioPlayer();
  final recent = <Track>[];
  final trending = getTracks('/tracks/trending');
  Future<List<Track>>? results;
  Future<List<Artist>>? artists;
  Track? current;
  int tab = 0;

  Future<void> play(Track t) async {
    setState(() {
      current = t;
      recent.removeWhere((x) => x.id == t.id);
      recent.insert(0, t);
    });
    try {
      await player.setUrl('$base/tracks/${t.id}/stream?app_name=$appName');
      player.play();
    } on PlayerInterruptedException {
      // Se eligió otra canción mientras cargaba.
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No se pudo reproducir. Prueba otra canción.')));
    }
  }

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  Widget songTile(Track t) => ListTile(
        leading: cover(t),
        title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(t.artist),
        selected: t.id == current?.id,
        onTap: () => play(t),
      );

  Widget songs(Future<List<Track>> future) => FutureBuilder<List<Track>>(
        future: future,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return const Center(child: Text('No se pudo cargar. Revisa tu conexión.'));
          }
          if (snap.data!.isEmpty) return const Center(child: Text('Sin resultados'));
          return ListView(children: snap.data!.map(songTile).toList());
        },
      );

  Widget searchTab() => Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: 'Canciones o artistas',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onSubmitted: (q) {
              if (q.trim().isEmpty) return;
              setState(() {
                results = getTracks('/tracks/search', {'query': q.trim()});
                artists = searchArtists(q.trim());
              });
            },
          ),
        ),
        if (artists != null)
          FutureBuilder<List<Artist>>(
            future: artists,
            builder: (_, snap) => SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final a in snap.data ?? <Artist>[])
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ActionChip(
                        avatar: const Icon(Icons.person),
                        label: Text(a.name),
                        onPressed: () => setState(() {
                          results = getTracks('/users/${a.id}/tracks');
                        }),
                      ),
                    ),
                ],
              ),
            ),
          ),
        Expanded(
          child: results == null
              ? const Center(child: Text('Busca tu música'))
              : songs(results!),
        ),
      ]);

  Widget miniPlayer(Track t) => ListTile(
        tileColor: const Color(0xFF282828),
        leading: cover(t),
        title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(t.artist),
        trailing: StreamBuilder<PlayerState>(
          stream: player.playerStateStream,
          builder: (_, snap) {
            final done = snap.data?.processingState == ProcessingState.completed;
            final playing = (snap.data?.playing ?? false) && !done;
            return IconButton(
              tooltip: playing ? 'Pausar' : 'Reproducir',
              icon: Icon(playing ? Icons.pause : Icons.play_arrow),
              onPressed: () {
                if (playing) {
                  player.pause();
                } else {
                  if (done) player.seek(Duration.zero);
                  player.play();
                }
              },
            );
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(['SonoraX', 'Buscar', 'Tu biblioteca'][tab])),
      body: [
        songs(trending),
        searchTab(),
        recent.isEmpty
            ? const Center(child: Text('Aquí verás lo que escuches'))
            : ListView(children: recent.map(songTile).toList()),
      ][tab],
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        if (current != null) miniPlayer(current!),
        NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home), label: 'Inicio'),
            NavigationDestination(icon: Icon(Icons.search), label: 'Buscar'),
            NavigationDestination(icon: Icon(Icons.library_music), label: 'Biblioteca'),
          ],
        ),
      ]),
    );
  }
}
