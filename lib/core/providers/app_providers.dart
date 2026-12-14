import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/app_repository.dart';
import '../data/demo_repository.dart';
import '../models/models.dart';

/// Overridden in main.dart with FirestoreRepository when Firebase is configured,
/// or DemoRepository when running locally / in tests without Firebase config.
final repositoryProvider = Provider<AppRepository>((ref) {
  return DemoRepository();
});

final currentUserProvider = StreamProvider<AppUser?>((ref) {
  return ref.watch(repositoryProvider).watchCurrentUser();
});

final allUsersProvider = StreamProvider<List<AppUser>>((ref) {
  return ref.watch(repositoryProvider).watchAllUsers();
});

final livePostsProvider = StreamProvider<List<PostItem>>((ref) {
  return ref.watch(repositoryProvider).watchLivePosts(limit: 30);
});

final pendingPostsProvider = StreamProvider<List<PostItem>>((ref) {
  return ref.watch(repositoryProvider).watchPendingPosts();
});

final myPostsProvider = StreamProvider.family<List<PostItem>, String>((ref, uid) {
  return ref.watch(repositoryProvider).watchMyPosts(uid);
});

final postByIdProvider = StreamProvider.family<PostItem?, String>((ref, postId) {
  return ref.watch(repositoryProvider).watchPost(postId);
});

final myReactionProvider =
    StreamProvider.family<ReactionType?, (String, String)>((ref, args) {
  return ref.watch(repositoryProvider).watchMyReaction(args.$1, args.$2);
});

final postCommentsProvider =
    StreamProvider.family<List<CommentItem>, String>((ref, postId) {
  return ref.watch(repositoryProvider).watchComments(postId);
});

final myConnectionsProvider =
    StreamProvider.family<List<ConnectionRecord>, String>((ref, uid) {
  return ref.watch(repositoryProvider).watchMyConnections(uid);
});

final committeeProvider = StreamProvider<List<CommitteeMember>>((ref) {
  return ref.watch(repositoryProvider).watchCommittee();
});

final eventsProvider = StreamProvider<List<EventItem>>((ref) {
  return ref.watch(repositoryProvider).watchEvents();
});

final calendarProvider = StreamProvider<List<CalendarEntry>>((ref) {
  return ref.watch(repositoryProvider).watchCalendar();
});

final liveAchievementsProvider = StreamProvider<List<AchievementItem>>((ref) {
  return ref.watch(repositoryProvider).watchLiveAchievements();
});

final pendingAchievementsProvider = StreamProvider<List<AchievementItem>>((ref) {
  return ref.watch(repositoryProvider).watchPendingAchievements();
});

final reportsProvider = StreamProvider<List<ReportItem>>((ref) {
  return ref.watch(repositoryProvider).watchReports();
});

final complaintsForHandlerProvider =
    StreamProvider.family<List<ComplaintItem>, AppUser>((ref, handler) {
  return ref.watch(repositoryProvider).watchComplaintsForHandler(handler);
});
