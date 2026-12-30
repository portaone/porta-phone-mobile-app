// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'group_mms_conversation_cubit.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$GroupMmsConversationState {


/// Create a copy of GroupMmsConversationState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$GroupMmsConversationStateCopyWith<GroupMmsConversationState> get copyWith => _$GroupMmsConversationStateCopyWithImpl<GroupMmsConversationState>(this as GroupMmsConversationState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as GroupMmsConversationState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is GroupMmsConversationState&&const DeepCollectionEquality().equals(other.numbers, _this.numbers)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.conversation, _this.conversation) || other.conversation == _this.conversation)&&const DeepCollectionEquality().equals(other.messages, _this.messages)&&const DeepCollectionEquality().equals(other.outboxMessages, _this.outboxMessages)&&const DeepCollectionEquality().equals(other.readCursors, _this.readCursors)&&(identical(other.fetchingHistory, _this.fetchingHistory) || other.fetchingHistory == _this.fetchingHistory)&&(identical(other.historyEndReached, _this.historyEndReached) || other.historyEndReached == _this.historyEndReached)&&(identical(other.busy, _this.busy) || other.busy == _this.busy));
}


@override
int get hashCode {
  final _this = this as GroupMmsConversationState;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.numbers),_this.status,_this.conversation,const DeepCollectionEquality().hash(_this.messages),const DeepCollectionEquality().hash(_this.outboxMessages),const DeepCollectionEquality().hash(_this.readCursors),_this.fetchingHistory,_this.historyEndReached,_this.busy);
}

@override
String toString() {
  final _this = this as GroupMmsConversationState;
  return 'GroupMmsConversationState(numbers: ${_this.numbers}, status: ${_this.status}, conversation: ${_this.conversation}, messages: ${_this.messages}, outboxMessages: ${_this.outboxMessages}, readCursors: ${_this.readCursors}, fetchingHistory: ${_this.fetchingHistory}, historyEndReached: ${_this.historyEndReached}, busy: ${_this.busy})';
}


}

/// @nodoc
abstract mixin class $GroupMmsConversationStateCopyWith<$Res>  {
  factory $GroupMmsConversationStateCopyWith(GroupMmsConversationState value, $Res Function(GroupMmsConversationState) _then) = _$GroupMmsConversationStateCopyWithImpl;
@useResult
$Res call({
 List<String> numbers, GroupMmsConversationStatus status, GroupMmsConversation? conversation, List<GroupMmsMessage> messages, List<GroupMmsOutboxMessageEntry> outboxMessages, List<GroupMmsMessageReadCursor> readCursors, bool fetchingHistory, bool historyEndReached, bool busy
});




}
/// @nodoc
class _$GroupMmsConversationStateCopyWithImpl<$Res>
    implements $GroupMmsConversationStateCopyWith<$Res> {
  _$GroupMmsConversationStateCopyWithImpl(this._self, this._then);

  final GroupMmsConversationState _self;
  final $Res Function(GroupMmsConversationState) _then;

/// Create a copy of GroupMmsConversationState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? numbers = null,Object? status = null,Object? conversation = freezed,Object? messages = null,Object? outboxMessages = null,Object? readCursors = null,Object? fetchingHistory = null,Object? historyEndReached = null,Object? busy = null,}) {
  return _then(GroupMmsConversationState(
numbers: null == numbers ? _self.numbers : numbers // ignore: cast_nullable_to_non_nullable
as List<String>,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as GroupMmsConversationStatus,conversation: freezed == conversation ? _self.conversation : conversation // ignore: cast_nullable_to_non_nullable
as GroupMmsConversation?,messages: null == messages ? _self.messages : messages // ignore: cast_nullable_to_non_nullable
as List<GroupMmsMessage>,outboxMessages: null == outboxMessages ? _self.outboxMessages : outboxMessages // ignore: cast_nullable_to_non_nullable
as List<GroupMmsOutboxMessageEntry>,readCursors: null == readCursors ? _self.readCursors : readCursors // ignore: cast_nullable_to_non_nullable
as List<GroupMmsMessageReadCursor>,fetchingHistory: null == fetchingHistory ? _self.fetchingHistory : fetchingHistory // ignore: cast_nullable_to_non_nullable
as bool,historyEndReached: null == historyEndReached ? _self.historyEndReached : historyEndReached // ignore: cast_nullable_to_non_nullable
as bool,busy: null == busy ? _self.busy : busy // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [GroupMmsConversationState].
extension GroupMmsConversationStatePatterns on GroupMmsConversationState {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({required TResult orElse(),}){
final _that = this;
switch (_that) {
case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(){
final _that = this;
switch (_that) {
case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(){
final _that = this;
switch (_that) {
case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({required TResult orElse(),}) {final _that = this;
switch (_that) {
case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>() {final _that = this;
switch (_that) {
case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>() {final _that = this;
switch (_that) {
case _:
  return null;

}
}

}

// dart format on
