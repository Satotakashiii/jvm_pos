import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_dartio/google_sign_in_dartio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart'; // To access your theme colors

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _initDesktopGoogleSignIn();
  }

  void _initDesktopGoogleSignIn() {
    // Register desktop credentials if on Windows/Mac/Linux
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      GoogleSignInDart.register(
        clientId: '953389236827-dnogf11990flmsadsn44c2cqj0lkr3u4.apps.googleusercontent.com', // Only Client ID is needed!
      );
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _isLoading = true);

    try {
      // --- DESKTOP TRICK: Sign out first to force the "Choose an account" screen ---
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        await GoogleSignIn().signOut();
      }

      final GoogleSignInAccount? googleUser = await GoogleSignIn().signIn();
      if (googleUser == null) {
        setState(() => _isLoading = false);
        return; // User cancelled
      }

      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
      final String? idToken = googleAuth.idToken;
      
      if (idToken == null) throw Exception('No ID Token found.');

      await Supabase.instance.client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );
      
    } catch (e) {
      debugPrint('Google Sign-In Error: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Login failed: $e'), backgroundColor: Colors.redAccent),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: slate,
      // SafeArea ensures it doesn't hide behind the status bar on mobile
      body: SafeArea(
        // Center perfectly aligns the card on Desktop, Tablet, and Phone
        child: Center(
          // SingleChildScrollView allows scrolling if the screen is tiny (e.g. landscape phone)
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              // Limits width on Desktop, allows full width on mobile if needed
              constraints: const BoxConstraints(maxWidth: 400),
              child: Container(
                // Removed the 'vertical: 40' margin here so Center works perfectly
                padding: const EdgeInsets.all(40),
                decoration: BoxDecoration(
                  color: slateDeep,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: teal.withOpacity(0.3)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min, // Keeps the column tight
                  children: [
                    // --- RESPONSIVE IMAGE SECTION ---
                    LayoutBuilder(
                      builder: (context, constraints) {

                        return Image.asset(
                        'assets/jvm_icon.png',
                        width: double.infinity,
                        height: 140,
                        fit: BoxFit.fill,
                      );
                      },
                    ),
                    // ------------------------------

                    const SizedBox(height: 24), // Slightly more space for breathing room
                    Text("JVM POS", 
                      style: TextStyle(color: textMain, fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 2)),
                    const SizedBox(height: 8),
                    Text("Sign in to sync your data", style: TextStyle(color: labelColor, fontSize: 14)),
                    const SizedBox(height: 30),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: _isLoading ? null : _signInWithGoogle,
                        icon: _isLoading 
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.login, color: Colors.white),
                        label: Text(
                          _isLoading ? "Signing in..." : "Sign in with Google",
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: teal,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}