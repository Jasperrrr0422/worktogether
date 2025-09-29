## 🛠️ Prerequisites

### 1️⃣ Install Flutter (Recommended with VS Code)

- Follow the official guide: [Flutter with VS Code](https://docs.flutter.dev/install/with-vs-code)
- **For users in China (optional for faster dependency downloads):**
  1. Configure environment variables (macOS default shell is zsh):  
     ```bash
     vim ~/.zshrc
     ```
  2. Add the following lines (replace `<flutter-install-path>` with your Flutter SDK path):  
     ```bash
     export PATH=<flutter-install-path>/bin:$PATH
     # Optional: China mirrors
     export PUB_HOSTED_URL=https://pub.flutter-io.cn
     export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
     export PATH="$HOME/.pub-cache/bin:$PATH"
     export PATH="/opt/homebrew/opt/ruby/bin:$PATH"

    Grant your Terminal app **Full Disk Access**: 
    - Open **System Settings → Privacy & Security → Full Disk Access**  
>    - Add your Terminal (e.g., Terminal, iTerm2) and enable it

     ```
  3. Apply the changes:  
     ```bash
     source ~/.zshrc
     ```
  4. Verify Flutter installation:  
     ```bash
     flutter --version
     ```

---

### 2️⃣ Install CocoaPods & Xcode CLI Tools (macOS)

- Install [Homebrew](https://brew.sh/) if not installed:  
  ```bash
  brew install cocoapods
  pod setup

💡 For users in China:
- It’s recommended to switch Homebrew to a domestic mirror before installing CocoaPods to improve download speed:
# Set Homebrew bottle source to a China mirror (example: USTC)
export HOMEBREW_BOTTLE_DOMAIN=https://mirrors.ustc.edu.cn/homebrew-bottles
brew install ruby
brew install cocoapods
pod setup

- Initialize Xcode command line tools (first time only):
    ```bash
    sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
    sudo xcodebuild -runFirstLaunch
---
### 3️⃣ iOS Tooling Setup
- See the official Flutter iOS setup guide:[https://docs.flutter.dev/platform-integration/ios/setup]


### 🚀 Run on iOS Simulator

1. **Open the iOS Simulator (comes with Xcode):**
   ```bash
   open -a Simulator
2. **Check available devices:**
   ```bash
   flutter devices

   This will list all connected iOS simulators, physical devices, and other supported platforms.
   Example output:
   iPhone 16 Plus (simulator) • AF625B13-CD9C-4FE4-9AFC-8FD8372AE406 • ios
   Chrome (web)               • chrome                               • web-javascript

3. **Run the app on a specific device:**

   - flutter pub get
   
    Copy the device ID (the long UUID) from the list above and run:
    
    flutter run -d <device-id>