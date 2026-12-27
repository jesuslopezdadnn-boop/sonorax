import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

const green = Color(0xFF1ED760);
const card = Color(0xFF242424);

void main() => runApp(MaterialApp(
      title: 'SonoraX',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: green,
        scaffoldBackgroundColor: const Color(0xFF121212),
      ),
      home: const Home(),
    ));

class Song {
  Song(this.id, this.title, this.artist, this.art);
  final String id, title, artist, art;
}

String clean(String s) => s
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&amp;', '&');

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  final keyInput = TextEditingController();
  final searchInput = TextEditingController();
  final recent = <Song>[];
  String? apiKey;
  Future<List<Song>>? popular, results;
  YoutubePlayerController? player;
  Song? current;
  int tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SharedPreferences.getInstance()
        .then((p) => useKey(p.getString('key') ?? ''));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) player?.pauseVideo();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    player?.close();
    super.dispose();
  }

  void useKey(String key) {
    if (!mounted) return;
    setState(() {
      apiKey = key;
      if (key.isNotEmpty) popular = loadPopular();
    });
  }

  Future<void> saveKey(String key) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('key', key);
    results = null;
    useKey(key);
  }

  Future<List<Song>> api(String path, Map<String, String> q) async {
    final uri = Uri.https('www.googleapis.com', '/youtube/v3/$path',
        {...q, 'part': 'snippet', 'maxResults': '25', 'key': apiKey!});
    final res = await http.get(uri);
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode != 200) {
      throw body['error']?['message'] ?? 'Error ${res.statusCode}';
    }
    return [
      for (final v in body['items'] as List)
        Song(
          v['id'] is String ? v['id'] : v['id']['videoId'],
          clean(v['snippet']['title']),
          clean(v['snippet']['channelTitle']).replaceAll(' - Topic', ''),
          v['snippet']['thumbnails']['medium']['url'],
        )
    ];
  }

  Future<List<Song>> loadPopular() async {
    const q = {'chart': 'mostPopular', 'videoCategoryId': '10'};
    try {
      return await api('videos', {...q, 'regionCode': 'VE'});
    } catch (_) {
      return api('videos', q);
    }
  }

  void search(String text) {
    if (text.trim().isEmpty) return;
    searchInput.text = text;
    setState(() {
      tab = 1;
      results = api('search', {
        'q': text.trim(),
        'type': 'video',
        'videoCategoryId': '10',
        'videoEmbeddable': 'true',
      });
    });
  }

  void play(Song s) {
    setState(() {
      current = s;
      recent.removeWhere((x) => x.id == s.id);
      recent.insert(0, s);
      if (player == null) {
        player = YoutubePlayerController.fromVideoId(
          videoId: s.id,
          autoPlay: true,
          params: const YoutubePlayerParams(showFullscreenButton: false),
        );
      } else {
        player!.loadVideoById(videoId: s.id);
      }
    });
  }

  Widget picture(String url, double size) => ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.network(url,
            width: size, height: size, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => SizedBox(
                width: size, height: size, child: const Icon(Icons.music_note))),
      );

  Widget tile(Song s) => ListTile(
        leading: picture(s.art, 52),
        title: Text(s.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: s.id == current?.id ? green : null)),
        subtitle: Text(s.artist, maxLines: 1),
        onTap: () => play(s),
      );

  Widget load(Future<List<Song>>? f, Widget Function(List<Song>) show) =>
      FutureBuilder<List<Song>>(
        future: f,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()));
          }
          if (snap.hasError) {
            return Padding(
                padding: const EdgeInsets.all(16),
                child: Text('No se pudo cargar: ${snap.error}'));
          }
          if (snap.data!.isEmpty) {
            return const Center(child: Text('Sin resultados'));
          }
          return show(snap.data!);
        },
      );

  Widget heading(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
        child: Text(t,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      );

  Widget carousel(List<Song> songs) => SizedBox(
        height: 200,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final s in songs)
            GestureDetector(
              onTap: () => play(s),
              child: Container(
                width: 140,
                margin: const EdgeInsets.only(left: 16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      picture(s.art, 140),
                      const SizedBox(height: 8),
                      Text(s.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ]),
              ),
            ),
        ]),
      );

  Widget homeTab() => ListView(children: [
        heading('Tus artistas'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GridView.count(
            crossAxisCount: 2,
            childAspectRatio: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final a in ['Anuel AA', 'Daddy Yankee', 'Bad Bunny', 'Karol G'])
                Material(
                  color: card,
                  borderRadius: BorderRadius.circular(6),
                  child: InkWell(
                    onTap: () => search(a),
                    child: Center(
                        child: Text(a,
                            style: const TextStyle(fontWeight: FontWeight.bold))),
                  ),
                ),
            ],
          ),
        ),
        heading('Popular ahora'),
        load(popular, carousel),
      ]);

  Widget searchTab() => Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: searchInput,
            textInputAction: TextInputAction.search,
            style: const TextStyle(color: Colors.black),
            decoration: const InputDecoration(
              filled: true,
              fillColor: Colors.white,
              hintText: '¿Qué quieres escuchar?',
              hintStyle: TextStyle(color: Colors.black54),
              prefixIcon: Icon(Icons.search, color: Colors.black),
              border: OutlineInputBorder(),
            ),
            onSubmitted: search,
          ),
        ),
        Expanded(
          child: results == null
              ? const Center(child: Text('Busca un artista o una canción'))
              : load(results,
                  (songs) => ListView(children: songs.map(tile).toList())),
        ),
      ]);

  Widget keyScreen() => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const Text('SonoraX', style: TextStyle(fontSize: 32, color: green)),
            const SizedBox(height: 16),
            const Text('Pega tu clave de YouTube. Se guarda solo en este teléfono.'),
            const SizedBox(height: 16),
            TextField(
                controller: keyInput,
                decoration: const InputDecoration(
                    labelText: 'Clave', border: OutlineInputBorder())),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                final k = keyInput.text.trim();
                if (k.isNotEmpty) saveKey(k);
              },
              child: const Text('Guardar'),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (apiKey == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (apiKey!.isEmpty) return keyScreen();
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(['SonoraX', 'Buscar', 'Tu biblioteca'][tab]),
        actions: [
          IconButton(
              tooltip: 'Cambiar clave',
              icon: const Icon(Icons.key),
              onPressed: () {
                player?.pauseVideo();
                saveKey('');
              }),
        ],
      ),
      body: [
        homeTab(),
        searchTab(),
        recent.isEmpty
            ? const Center(child: Text('Aquí verás lo que escuches'))
            : ListView(children: recent.map(tile).toList()),
      ][tab],
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        if (player != null) ...[
          YoutubePlayer(controller: player!, aspectRatio: 16 / 9),
          ListTile(
            tileColor: card,
            title: Text(current!.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(current!.artist, maxLines: 1),
            trailing: YoutubeValueBuilder(
              controller: player,
              builder: (_, value) {
                final playing = value.playerState == PlayerState.playing;
                return IconButton(
                  tooltip: playing ? 'Pausar' : 'Reproducir',
                  icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                  onPressed: () =>
                      playing ? player!.pauseVideo() : player!.playVideo(),
                );
              },
            ),
          ),
        ],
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
