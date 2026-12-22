import 'package:flutter/material.dart';
import '../services/trips_parser.dart';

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
  bool cinema = false;

  Future<void> addFilm(List<String> extra) async {
    String link='';
    final form=GlobalKey<FormState>();
    final result=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Add a YouTube video'),
      content:Form(key:form,child:TextFormField(autofocus:true,keyboardType:TextInputType.url,
        decoration:const InputDecoration(labelText:'Video or Short URL'),
        onChanged:(value)=>link=value.trim(),
        validator:(_)=>TripsParser.isTripVideoUrl(link)&&!link.contains('instagram.com')&&
          !extra.contains(link)&&link!=widget.trip['videoUrl']?null:'Use a different YouTube link.',
      )),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
        FilledButton(onPressed:(){if(form.currentState!.validate())Navigator.pop(ctx,link);},child:const Text('Add video')),
      ],
    ));
    if(result!=null&&mounted)widget.onChange('moreVideos',[...extra,result].join(' '));
  }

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
    final extra=(t['moreVideos']??'').toString().split(' ').where((s)=>s.isNotEmpty).toList();
    final mainUrl=(t['videoUrl']??'').toString().trim();
    final primary=TripsParser.isTripVideoUrl(mainUrl)&&!mainUrl.contains('instagram.com');
    final films=[if(primary)mainUrl,...extra];
    final positions=(t['videoPositions']??'').toString().split(',');
    final posters=(t['videoPosters']??'').toString().split(',');
    while(positions.length<films.length){positions.add(positions.length.toString());}
    while(posters.length<films.length){posters.add('');}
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
        ExpansionTile(tilePadding:EdgeInsets.zero,title:const Text('Gallery videos and thumbnails'),
          subtitle:Text('${films.length} videos · ${photos.length} photos'),children:[
            const Text('Use Trip video for the main link. Videos play to the end. Arrange photos in Gallery Photos.'),
            for(int i=0;i<films.length;i++) ...[
              ListTile(contentPadding:EdgeInsets.zero,title:Text(primary&&i==0?'Main video':'Video ${i+1}'),
                subtitle:Text(films[i],maxLines:1,overflow:TextOverflow.ellipsis),
                trailing:primary&&i==0?null:IconButton(tooltip:'Remove video',icon:const Icon(Icons.remove_circle_outline),onPressed:(){
                  extra.removeAt(i-(primary?1:0));
                  positions.removeAt(i);posters.removeAt(i);
                  widget.onChange('moreVideos',extra.isEmpty?null:extra.join(' '));
                  widget.onChange('videoPositions',positions.isEmpty?null:positions.join(','));
                  widget.onChange('videoPosters',posters.isEmpty?null:posters.join(','));
                })),
              DropdownButtonFormField<int>(
                key:ValueKey('position-${films[i]}-${positions[i]}-${photos.length}'),
                decoration:const InputDecoration(labelText:'Gallery position'),
                initialValue:(int.tryParse(positions[i])??i).clamp(0,photos.length+films.length-1).toInt(),
                items:[for(int j=0;j<photos.length+films.length;j++)DropdownMenuItem(value:j,child:Text('Position ${j+1}'))],
                onChanged:(v){if(v!=null){positions[i]=v.toString();widget.onChange('videoPositions',positions.join(','));}},
              ),
              DropdownButtonFormField<String>(
                key:ValueKey('poster-${films[i]}-${posters[i]}-${photos.length}'),
                decoration:const InputDecoration(labelText:'Video thumbnail'),
                isExpanded:true,initialValue:photos.contains(posters[i])?posters[i]:'',
                items:[const DropdownMenuItem(value:'',child:Text('YouTube thumbnail')),
                  for(final path in photos.toSet()) DropdownMenuItem(value:path,child:Row(children:[
                    SizedBox(width:48,height:32,child:photo(photos.indexOf(path))),const SizedBox(width:8),Text('Photo ${photos.indexOf(path)+1}')
                  ]))],
                onChanged:(v){posters[i]=v??'';widget.onChange('videoPosters',posters.join(','));},
              ),
            ],
            TextButton.icon(onPressed:()=>addFilm(extra),icon:const Icon(Icons.add),label:const Text('Add YouTube video')),
          ]),
          SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Muted YouTube preview'),
            subtitle:const Text('Play videos automatically in gallery order. Visitors can always choose photos.'),
            value:t['galleryPlayback']=='muted',
            onChanged:(v)=>widget.onChange('galleryPlayback',v?'muted':null)),
        if (layout != 'classic') ...[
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
