import 'package:flutter/material.dart';

class PageLayoutEditor extends StatefulWidget {
  final Map trip;
  final String Function(String) imageUrl;
  final void Function(String, String?) onChange;
  const PageLayoutEditor({super.key, required this.trip, required this.imageUrl, required this.onChange});
  @override
  State<PageLayoutEditor> createState() => _PageLayoutEditorState();
}

class _PageLayoutEditorState extends State<PageLayoutEditor> {
  static const sections = {
    'about':'Overview', 'highlights':'Highlights', 'itinerary':'Itinerary',
    'includes':'Inclusions and exclusions', 'pickup':'Pickup points',
    'carry':'Things to carry', 'suitable':'Who can join', 'policy':'Cancellation',
    'guidelines':'Guidelines', 'faq':'FAQs', 'custom':'Extra sections',
    'reviews':'Traveller reviews', 'related':'Similar trips',
  };
  String device = 'Phone';
  bool cinema = true;

  @override
  Widget build(BuildContext context) {
    final t = widget.trip;
    final layout = t['pageLayout'] ?? 'inherit';
    final order = (t['pageSections'] ?? '').toString().split(',')
        .where((k) => sections.containsKey(k.replaceFirst('!', ''))).toList();
    for (final key in sections.keys) {
      if (!order.contains(key) && !order.contains('!$key')) order.add(key);
    }
    final photos = List<String>.from(t['galleryImages'] ?? []);
    if (photos.isEmpty && t['image'] is String) photos.add(t['image']);
    Widget photo(int i) {
      const placeholder = ColoredBox(color: Color(0xff17463e),child: Center(child: Icon(Icons.landscape,color: Colors.white)));
      return photos.isEmpty ? placeholder : Image.network(widget.imageUrl(photos[i % photos.length]),
        fit: BoxFit.cover, errorBuilder: (_, err, stack) => placeholder);
    }
    final wide = device != 'Phone';
    final showCinema = layout == 'inherit' ? cinema : layout == 'cinematic';
    void save() => widget.onChange('pageSections', order.join(','));
    return Card(child: Padding(padding: const EdgeInsets.all(16),child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children:[
        Text('Trip page layout', style: Theme.of(context).textTheme.titleMedium),
        Wrap(spacing: 6,children:[
          for (final entry in const {'inherit':'Website default','classic':'Classic','cinematic':'Cinematic'}.entries)
            ChoiceChip(label: Text(entry.value), selected: layout == entry.key,
              onSelected: (_) => widget.onChange('pageLayout',entry.key == 'inherit' ? null : entry.key)),
        ]),
        const Text('Classic keeps the photo slider. Cinematic puts the trip film and photos above the title.'),
        ExpansionTile(tilePadding: EdgeInsets.zero, title: const Text('Gallery preview'), children:[
          if (layout == 'inherit')
            SwitchListTile(title: const Text('Preview Cinematic'), subtitle: const Text('Preview only. Website settings control the default.'),
              value: cinema, onChanged: (v) => setState(() => cinema = v)),
          Wrap(children:[for(final size in ['Phone','Tablet','Desktop'])
            ChoiceChip(label:Text(size),selected:size==device,onSelected:(_)=>setState(()=>device=size))]),
          Center(child: SizedBox(width: wide ? (device=='Tablet'?420:640):270,
            child: AspectRatio(aspectRatio: showCinema && wide ? 2.6 : 16/9,
              child: ClipRRect(borderRadius: BorderRadius.circular(12),child: Row(crossAxisAlignment: CrossAxisAlignment.stretch,children:[
                Expanded(flex:2,child:Stack(fit:StackFit.expand,children:[
                  photo(0),
                  if (showCinema && (t['videoUrl']??'').toString().isNotEmpty)
                    const Center(child: CircleAvatar(backgroundColor:Colors.black54,child:Icon(Icons.play_arrow,color:Colors.white))),
                ])),
                if (showCinema && wide && photos.length>1) ...[
                  const SizedBox(width:4),
                  Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                    Expanded(child:photo(1)),const SizedBox(height:4),Expanded(child:photo(2))
                  ])),
                ],
              ]))))),
          const Text('Layout preview using gallery photos. Video plays on the website.'),
        ]),
        if (layout != 'classic') ...[
          SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Muted YouTube preview'),
            subtitle:const Text('Cinematic only. Visitors can always choose photos.'),
            value:t['galleryPlayback']=='muted',
            onChanged:(v)=>widget.onChange('galleryPlayback',v?'muted':null)),
          ExpansionTile(title:const Text('Arrange Cinematic sections'),tilePadding:EdgeInsets.zero,children:[
            for(int i=0;i<order.length;i++)
              Column(children:[
                CheckboxListTile(contentPadding:EdgeInsets.zero,title:Text(sections[order[i].replaceFirst('!', '')]!),
                  value:!order[i].startsWith('!'),onChanged:(v){
                    order[i]=v==true?order[i].replaceFirst('!', ''):'!${order[i]}';
                    save();
                  }),
                Row(mainAxisAlignment:MainAxisAlignment.end,children:[
                  for(final delta in [-1,1])
                    IconButton(tooltip:delta<0?'Move up':'Move down',icon:Icon(delta<0?Icons.arrow_upward:Icons.arrow_downward),
                      onPressed:i+delta<0||i+delta>=order.length?null:(){
                        order.insert(i+delta,order.removeAt(i));save();
                      }),
                ]),
              ]),
            TextButton(onPressed:()=>widget.onChange('pageSections',null),child:const Text('Reset section order and visibility')),
          ]),
        ],
      ])));
  }
}
