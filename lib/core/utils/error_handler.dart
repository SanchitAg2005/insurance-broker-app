import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ErrorHandler {
  static String getErrorMessage(Object error) {
    // Proactively log raw diagnostics to development console only (never shown to end-user)
    if (kDebugMode) {
      debugPrint("BrokerLedger Secure Diagnostic Raw Error: $error");
    }

    if (error is SocketException) {
      return "No internet connection. Please check your network and try again.";
    } else if (error is TimeoutException) {
      return "Connection timed out. The server took too long to respond.";
    } else if (error is PostgrestException) {
      // Security Hardening: Avoid exposing raw database schema, table names, and column queries in production
      return "Cloud database service is temporarily unavailable. Please try again.";
    } else if (error is StorageException) {
      // Security Hardening: Avoid exposing raw storage bucket names and folder path layouts in production
      return "Document vault service is temporarily unavailable. Please try again.";
    } else {
      final str = error.toString().toLowerCase();
      
      // Strict network/DNS lookups and OS socket error checks
      if (str.contains('socketexception') || 
          str.contains('failed host lookup') || 
          str.contains('errno = 11001') ||
          str.contains('no such host is known')) {
        return "No internet connection. Please check your network and try again.";
      }
      if (str.contains('timeout')) {
        return "Connection timed out. The server took too long to respond.";
      }
      
      // Security Hardening: Catch customize client/network exceptions from http package and mask all Supabase domains/IDs
      if (str.contains('clientexception') || str.contains('http') || str.contains('supabase.co')) {
        return "Connection failed. Please check your internet connection and try again.";
      }
      
      return "An unexpected error occurred. Please try again.";
    }
  }
}
