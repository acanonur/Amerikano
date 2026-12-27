# The libraries bring their own rules. Readable crash reports in the Play Console need the line numbers:
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
# Google sign-in is found by name at run time.
-if class androidx.credentials.CredentialManager
-keep class androidx.credentials.playservices.** { *; }
