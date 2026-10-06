import 'package:flutter/foundation.dart';

/// A typed failure that presentation code can render without knowing whether it
/// came from Firestore, Hive, or the network stack.
@immutable
class AppFailure implements Exception {
  const AppFailure(
    this.message, {
    this.kind = FailureKind.unknown,
    this.cause,
    this.stackTrace,
  });

  const AppFailure.network([String? message])
      : message = message ?? 'No internet connection.',
        kind = FailureKind.network,
        cause = null,
        stackTrace = null;

  const AppFailure.notFound([String? message])
      : message = message ?? 'We could not find what you were looking for.',
        kind = FailureKind.notFound,
        cause = null,
        stackTrace = null;

  const AppFailure.auth([String? message])
      : message = message ?? 'Sign-in failed. Please try again.',
        kind = FailureKind.auth,
        cause = null,
        stackTrace = null;

  const AppFailure.cancelled([String? message])
      : message = message ?? 'Cancelled.',
        kind = FailureKind.cancelled,
        cause = null,
        stackTrace = null;

  /// Human-readable, already safe to show in the UI. Never contains a raw
  /// exception string — those go in [cause].
  final String message;
  final FailureKind kind;
  final Object? cause;
  final StackTrace? stackTrace;

  /// True when retrying the same operation could plausibly succeed.
  bool get isRetryable => kind == FailureKind.network || kind == FailureKind.unknown;

  @override
  String toString() => 'AppFailure(${kind.name}: $message)';
}

enum FailureKind { network, notFound, auth, permission, storage, cancelled, unknown }

/// A lightweight `Either`-style result.
///
/// Used for operations the UI must branch on (sign-in, sync). Read paths use
/// Riverpod's `AsyncValue` instead, which already models loading/data/error.
sealed class Result<T> {
  const Result();

  const factory Result.success(T value) = Success<T>;
  const factory Result.failure(AppFailure failure) = Failure<T>;

  bool get isSuccess => this is Success<T>;
  bool get isFailure => this is Failure<T>;

  T? get valueOrNull => switch (this) {
        Success<T>(:final T value) => value,
        Failure<T>() => null,
      };

  AppFailure? get failureOrNull => switch (this) {
        Success<T>() => null,
        Failure<T>(:final AppFailure failure) => failure,
      };

  R when<R>({
    required R Function(T value) success,
    required R Function(AppFailure failure) failure,
  }) =>
      switch (this) {
        Success<T>(value: final T v) => success(v),
        Failure<T>(failure: final AppFailure f) => failure(f),
      };
}

final class Success<T> extends Result<T> {
  const Success(this.value);
  final T value;
}

final class Failure<T> extends Result<T> {
  const Failure(this.failure);
  final AppFailure failure;
}
