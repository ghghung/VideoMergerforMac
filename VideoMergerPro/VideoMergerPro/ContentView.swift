import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var projects: [Project] = []
    @State private var currentProject: Project?
    @State private var selectedProjectID: UUID?
    
    func saveProjects() {
        if let current = currentProject {
            if let index = projects.firstIndex(where: { $0.id == current.id }) {
                projects[index] = current
            } else {
                projects.append(current)
            }
        }
        if let data = try? JSONEncoder().encode(projects) {
            UserDefaults.standard.set(data, forKey: "SavedProjects")
        }
    }
    
    func loadProjects() {
        if let data = UserDefaults.standard.data(forKey: "SavedProjects"),
           let decoded = try? JSONDecoder().decode([Project].self, from: data) {
            projects = decoded
        }
    }
    
    func deleteProject(_ project: Project) {
        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            projects.remove(at: index)
            // Nếu đang chọn project bị xoá thì reset
            if currentProject?.id == project.id {
                currentProject = nil
                selectedProjectID = nil
            }
            // Lưu lại danh sách mới
            if let data = try? JSONEncoder().encode(projects) {
                UserDefaults.standard.set(data, forKey: "SavedProjects")
            }
        }
    }
    
    var body: some View {
        NavigationView {
            // --- Sidebar Danh sách Project ---
            List(selection: $selectedProjectID) {
                Section(header: Text("Projects")) {
                    ForEach(projects) { project in
                        HStack {
                            Text(project.name)
                                .tag(project.id)
                            
                            Spacer()
                            
                            // NÚT XÓA PROJECT (X)
                            Button(action: {
                                deleteProject(project)
                            }) {
                                Image(systemName: "trash") // Hoặc "xmark.circle"
                                    .foregroundColor(.red)
                            }
                            .buttonStyle(PlainButtonStyle()) // Để không kích hoạt chọn row
                        }
                    }
                }
            }
            .listStyle(SidebarListStyle())
            .frame(minWidth: 220)
            .toolbar {
                Button(action: {
                    let newProject = Project(name: "Project \(projects.count + 1)")
                    projects.append(newProject)
                    currentProject = newProject
                    selectedProjectID = newProject.id
                }) {
                    Label("New Project", systemImage: "plus")
                }
            }
            .onChange(of: selectedProjectID) { newID in
                if let id = newID, let found = projects.first(where: { $0.id == id }) {
                    currentProject = found
                }
            }
            
            // --- Vùng Chính ---
            if let _ = currentProject {
                ProjectDetailView(project: Binding(
                    get: { currentProject! },
                    set: { currentProject = $0; saveProjects() }
                ))
            } else {
                Text("Select or Create a Project")
                    .font(.largeTitle)
                    .foregroundColor(.secondary)
            }
        }
        .onAppear {
            loadProjects()
        }
    }
}

struct ProjectDetailView: View {
    @Binding var project: Project
    @StateObject var engine = CompositionEngine()
    @State private var isTargetDurationEnabled: Bool = false
    
    func checkLoopStatus() {
        let vLoop = project.videoItems.last?.isLooping ?? false
        let aLoop = project.audioItems.last?.isLooping ?? false
        isTargetDurationEnabled = vLoop && aLoop
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header Settings
            HStack {
                TextField("Project Name", text: $project.name)
                    .font(.title2)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .frame(width: 250)
                Spacer()
                Button("Save") { /* Auto-save bindings handle this */ }
            }
            .padding()
            .background(Color(NSColor.controlBackgroundColor))
            
            HStack(spacing: 0) {
                // --- Vùng Video ---
                VStack {
                    Text("VIDEO TRACK")
                        .font(.headline)
                        .padding(.top)
                    
                    List {
                        ForEach(Array(project.videoItems.enumerated()), id: \.element.id) { index, item in
                            HStack {
                                Text("\(index + 1). \(item.name)")
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Text(item.durationString)
                                    .foregroundColor(.secondary)
                                    .font(.caption)
                                
                                // NÚT XÓA FILE (X)
                                Button(action: {
                                    project.videoItems.remove(at: index)
                                    checkLoopStatus()
                                }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.red)
                                }
                                .buttonStyle(PlainButtonStyle())
                                
                                // Checkbox Loop
                                if index == project.videoItems.count - 1 {
                                    Toggle("Loop", isOn: $project.videoItems[index].isLooping)
                                        .toggleStyle(CheckboxToggleStyle())
                                        .onChange(of: project.videoItems[index].isLooping) { _ in checkLoopStatus() }
                                }
                            }
                        }
                        .onMove { src, dst in
                            project.videoItems.move(fromOffsets: src, toOffset: dst)
                            for i in 0..<project.videoItems.count { project.videoItems[i].isLooping = false }
                        }
                    }
                    .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                        loadMedia(providers: providers, isVideo: true)
                        return true
                    }
                    .background(Color(NSColor.alternatingContentBackgroundColors[0]))
                }
                .frame(minWidth: 300)
                
                Divider()
                
                // --- Vùng Audio ---
                VStack {
                    Text("AUDIO TRACK")
                        .font(.headline)
                        .padding(.top)
                    
                    Toggle("Fade In (5s)", isOn: $project.isAudioFadeIn)
                        .padding(.horizontal)
                    
                    List {
                        ForEach(Array(project.audioItems.enumerated()), id: \.element.id) { index, item in
                            HStack {
                                Image(systemName: "music.note")
                                Text("\(index + 1). \(item.name)")
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Text(item.durationString)
                                    .foregroundColor(.secondary)
                                    .font(.caption)
                                
                                // NÚT XÓA FILE (X)
                                Button(action: {
                                    project.audioItems.remove(at: index)
                                    checkLoopStatus()
                                }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.red)
                                }
                                .buttonStyle(PlainButtonStyle())

                                if index == project.audioItems.count - 1 {
                                    Toggle("Loop", isOn: $project.audioItems[index].isLooping)
                                        .toggleStyle(CheckboxToggleStyle())
                                        .onChange(of: project.audioItems[index].isLooping) { _ in checkLoopStatus() }
                                }
                            }
                        }
                        .onMove { src, dst in
                            project.audioItems.move(fromOffsets: src, toOffset: dst)
                            for i in 0..<project.audioItems.count { project.audioItems[i].isLooping = false }
                        }
                    }
                    .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                        loadMedia(providers: providers, isVideo: false)
                        return true
                    }
                    .background(Color(NSColor.alternatingContentBackgroundColors[0]))
                }
                .frame(minWidth: 300)
            }
            
            // --- Footer ---
            VStack {
                Divider()
                HStack {
                    Text("End Time:")
                    TextField("00:05:00", text: $project.targetDurationString)
                        .frame(width: 70)
                        .disabled(!isTargetDurationEnabled)
                        .opacity(isTargetDurationEnabled ? 1.0 : 0.5)
                    
                    Text(isTargetDurationEnabled ? "(Manual)" : "(Auto)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    if engine.isExporting {
                        HStack {
                            ProgressView(value: engine.exportProgress, total: 1.0)
                                .progressViewStyle(LinearProgressViewStyle())
                                .frame(width: 150)
                            Text("\(Int(engine.exportProgress * 100))%")
                                .font(.caption)
                            
                            // NÚT DỪNG RENDER (X)
                            Button(action: {
                                engine.cancelExport()
                            }) {
                                Image(systemName: "xmark.octagon.fill")
                                    .foregroundColor(.red)
                                    .font(.title2)
                            }
                            .buttonStyle(PlainButtonStyle())
                            .help("Stop Export")
                        }
                    } else {
                        Button("EXPORT VIDEO") {
                            let panel = NSSavePanel()
                            panel.allowedContentTypes = [.mpeg4Movie]
                            panel.nameFieldStringValue = "\(project.name).mp4"
                            panel.begin { response in
                                if response == .OK, let url = panel.url {
                                    engine.exportVideo(project: project, outputURL: url)
                                }
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(project.videoItems.isEmpty)
                    }
                }
                .padding()
            }
            .background(Color(NSColor.windowBackgroundColor))
        }
        .onAppear { checkLoopStatus() }
        .alert(item: $engine.errorMessage) { err in
             Alert(title: Text("Thông báo"), message: Text(err), dismissButton: .default(Text("OK")))
        }
    }
    
    func loadMedia(providers: [NSItemProvider], isVideo: Bool) {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { (data, error) in
                    guard let urlData = data as? Data,
                          let urlString = String(data: urlData, encoding: .utf8),
                          let url = URL(string: urlString) else { return }
                    
                    let asset = AVAsset(url: url)
                    let duration = CMTimeGetSeconds(asset.duration)
                    
                    if isVideo && asset.tracks(withMediaType: .video).isEmpty { return }
                    if !isVideo && asset.tracks(withMediaType: .audio).isEmpty { return }

                    let newItem = MediaItem(url: url, name: url.lastPathComponent, duration: duration)
                    
                    DispatchQueue.main.async {
                        if isVideo {
                            if let last = project.videoItems.last, last.isLooping { return }
                            project.videoItems.append(newItem)
                        } else {
                            if let last = project.audioItems.last, last.isLooping { return }
                            project.audioItems.append(newItem)
                        }
                        checkLoopStatus()
                    }
                }
            }
        }
    }
}

extension String: Identifiable {
    public var id: String { self }
}
