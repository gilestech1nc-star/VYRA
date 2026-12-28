import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../auth/auth_screen.dart';

class PostCommentsSheet extends StatefulWidget {
  const PostCommentsSheet({super.key, required this.postId});
  final String postId;
  @override
  State<PostCommentsSheet> createState() => _PostCommentsSheetState();
}
class _PostCommentsSheetState extends State<PostCommentsSheet> {
  final db = Supabase.instance.client;
  final input = TextEditingController();
  late Future<List<Map<String,dynamic>>> future;
  bool sending = false;
  @override
  void initState(){super.initState();future=load();}
  Future<List<Map<String,dynamic>>> load() async {
    final rows=await db.from('post_comments')
      .select('id,author_id,body,created_at,edited_at,profiles!post_comments_author_id_fkey(display_name,username,avatar_url)')
      .eq('post_id',widget.postId).order('created_at');
    return List<Map<String,dynamic>>.from(rows);
  }
  void reload(){if(mounted)setState(()=>future=load());}
  void message(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<void> signIn() async {
    await showModalBottomSheet<void>(context:context,isScrollControlled:true,useSafeArea:true,
      showDragHandle:true,builder:(_)=>const AuthScreen());
    if(mounted)setState((){});
  }
  Future<void> send() async {
    final user=db.auth.currentUser, body=input.text.trim();
    if(user==null){await signIn();return;}
    if(body.isEmpty||sending)return;
    setState(()=>sending=true);
    try{
      await db.from('post_comments').insert({'post_id':widget.postId,'author_id':user.id,'body':body});
      input.clear();reload();
    }on PostgrestException catch(e){message(e.message);}
    catch(_){message('Could not send your comment. Please try again.');}
    finally{if(mounted)setState(()=>sending=false);}
  }
  Future<void> menu(Map<String,dynamic> row) async {
    if(row['author_id']!=db.auth.currentUser?.id)return;
    final choice=await showModalBottomSheet<String>(context:context,showDragHandle:true,
      builder:(c)=>SafeArea(child:Wrap(children:[
        ListTile(leading:const Icon(Icons.edit_outlined),title:const Text('Edit comment'),onTap:()=>Navigator.pop(c,'edit')),
        ListTile(leading:const Icon(Icons.delete_outline,color:Colors.red),title:const Text('Delete comment'),onTap:()=>Navigator.pop(c,'delete')),
      ])));
    if(choice=='edit')await edit(row);
    if(choice=='delete')await delete(row);
  }
  Future<void> edit(Map<String,dynamic> row) async {
    final ctl=TextEditingController(text:row['body'] as String? ?? '');
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Edit comment'),
      content:TextField(controller:ctl,autofocus:true,minLines:2,maxLines:5,maxLength:3000,
        decoration:const InputDecoration(hintText:'Update your comment')),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Save'))]));
    final body=ctl.text.trim();ctl.dispose();
    if(ok!=true||body.isEmpty)return;
    try{
      await db.from('post_comments').update({'body':body,'edited_at':DateTime.now().toUtc().toIso8601String()})
        .eq('id',row['id'] as String).eq('author_id',db.auth.currentUser!.id);
      reload();
    }on PostgrestException catch(e){message(e.message);}
    catch(_){message('Could not update this comment.');}
  }
  Future<void> delete(Map<String,dynamic> row) async {
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Delete comment?'),content:const Text('This comment will be removed.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Delete'))]));
    if(ok!=true)return;
    try{
      await db.from('post_comments').delete().eq('id',row['id'] as String)
        .eq('author_id',db.auth.currentUser!.id);
      reload();
    }on PostgrestException catch(e){message(e.message);}
    catch(_){message('Could not delete this comment.');}
  }
  @override
  void dispose(){input.dispose();super.dispose();}
  @override
  Widget build(BuildContext context){
    final c=Theme.of(context).colorScheme, user=db.auth.currentUser;
    return Padding(padding:EdgeInsets.fromLTRB(16,8,16,MediaQuery.viewInsetsOf(context).bottom+16),
      child:SizedBox(height:MediaQuery.sizeOf(context).height*.72,
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Row(children:[Expanded(child:Text('Comments',style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w900))),
            IconButton(onPressed:reload,icon:const Icon(Icons.refresh_rounded))]),
          const SizedBox(height:8),
          Expanded(child:FutureBuilder<List<Map<String,dynamic>>>(future:future,builder:(context,s){
            if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
            if(s.hasError)return Center(child:TextButton(onPressed:reload,child:const Text('Could not load comments. Retry')));
            final rows=s.data??[];
            if(rows.isEmpty)return Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
              Icon(Icons.forum_outlined,size:42,color:c.onSurfaceVariant),const SizedBox(height:8),
              const Text('No comments yet',style:TextStyle(fontWeight:FontWeight.w800)),
              Text('Start a thoughtful conversation.',style:TextStyle(color:c.onSurfaceVariant))]));
            return ListView.separated(itemCount:rows.length,separatorBuilder:(_,__)=>const SizedBox(height:10),
              itemBuilder:(context,i){
                final row=rows[i], profile=row['profiles'] as Map<String,dynamic>?;
                final mine=row['author_id']==user?.id, avatar=profile?['avatar_url'] as String?;
                final name=(profile?['display_name'] as String?)?.trim();
                return InkWell(onTap:mine?()=>menu(row):null,borderRadius:BorderRadius.circular(16),
                  child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    CircleAvatar(radius:19,backgroundImage:avatar!=null&&avatar.isNotEmpty?NetworkImage(avatar):null,
                      child:avatar==null||avatar.isEmpty?Text(name!=null&&name.isNotEmpty?name[0].toUpperCase():'V'):null),
                    const SizedBox(width:10),
                    Expanded(child:Container(padding:const EdgeInsets.all(12),
                      decoration:BoxDecoration(color:c.surfaceContainerLow,borderRadius:BorderRadius.circular(16)),
                      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                        Row(children:[Expanded(child:Text(name?.isNotEmpty==true?name!:'VYRA member',
                          style:const TextStyle(fontWeight:FontWeight.w800,fontSize:13))),
                          if(mine)Icon(Icons.more_horiz_rounded,size:18,color:c.onSurfaceVariant)]),
                        const SizedBox(height:4),Text(row['body'] as String? ?? '',style:const TextStyle(height:1.4)),
                        if(row['edited_at']!=null)Text('Edited',style:TextStyle(fontSize:10,color:c.onSurfaceVariant)),
                      ]))),
                  ]));
              });
          })),
          const SizedBox(height:10),
          if(user==null)FilledButton.tonalIcon(onPressed:signIn,icon:const Icon(Icons.lock_open_rounded),label:const Text('Sign in to comment'))
          else Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
            Expanded(child:TextField(controller:input,minLines:1,maxLines:4,maxLength:3000,
              textCapitalization:TextCapitalization.sentences,decoration:InputDecoration(hintText:'Add a comment…',counterText:'',
                filled:true,fillColor:c.surfaceContainerLow,border:OutlineInputBorder(borderRadius:BorderRadius.circular(22),borderSide:BorderSide.none)))),
            const SizedBox(width:8),IconButton.filled(onPressed:sending?null:send,
              icon:sending?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.send_rounded)),
          ]),
        ])));
  }
}