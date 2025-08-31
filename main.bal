import ballerina/http;
import ballerina/io;
import ballerina/log;

// --- Data Models ---
type Chapter record {
    string id;
    string title;
    string content;
    int views;
    string[] comments;
};

type Story record {
    string id;
    string title;
    Chapter[] chapters;
};

// In-memory storage
final map<Story> stories = {};
final map<map<string>> userProgress = {}; // user -> storyId -> chapterId

// --- Writers' Service ---

http:Listener writerListener = new(9090, config = {
    cors: {
        allowOrigins: ["*"],
        allowMethods: ["GET", "POST", "OPTIONS"],
        allowHeaders: ["Content-Type"]
    }
});


service /writers on writerListener {
    resource function post story(@http:Payload Story newStory) returns string {
        stories[newStory.id] = newStory;
        log:printInfo("Story added: " + newStory.title);
        return "Story added: " + newStory.title;
    }

    resource function post story/[string storyId]/chapter(@http:Payload Chapter newChapter) returns string {
        Story? st = stories[storyId];
        if st is Story {
            st.chapters.push(newChapter);
            stories[storyId] = st;
            log:printInfo("Chapter " + newChapter.title + " of story " + storyId);
            return "Chapter " + newChapter.title + " of story " + storyId;
        } else {
            return "Story not found.";
        }
    }
}

// --- Viewers' Service ---
service /readers on new http:Listener(9091) {
    
    // Get all stories
    resource function get stories() returns Story[] {
        return stories.toArray();
    }

    // Read a specific chapter
    resource function get story/[string storyId]/chapter/[string chapterId]/user/[string userId]() returns Chapter|error {
        Story? st = stories[storyId];
        if st is Story {
            boolean found = false;
            int i = 0;
            foreach var chap in st.chapters {
                if chap.id == chapterId {
                    st.chapters[i].views += 1; // persist view count
                    found = true;
                    break;
                }
                i += 1;
            }
            if found {
                stories[storyId] = st;

                // Save user progress
                if !userProgress.hasKey(userId) {
                    userProgress[userId] = {};
                }
                userProgress[userId][storyId] = chapterId;

                log:printInfo("User " + userId + " read chapter " + chapterId + " of story " + storyId);
                return st.chapters[i];
            }
        }
        return error("Chapter not found");
    }

    // Get user progress
    resource function get progress/[string userId]() returns map<string>|string {
        map<string>? prog = userProgress[userId];
        if prog is map<string> {
            return prog;
        }
        return "No progress found.";
    }

    // Add a comment to a chapter
    resource function post story/[string storyId]/chapter/[string chapterId]/comment(@http:Payload string comment) returns string {
        Story? st = stories[storyId];
        if st is Story {
            boolean found = false;
            int i = 0;
            foreach var chap in st.chapters {
                if chap.id == chapterId {
                    st.chapters[i].comments.push(comment); // persist comment
                    found = true;
                    break;
                }
                i += 1;
            }
            if found {
                stories[storyId] = st;
                log:printInfo("Comment added to chapter " + chapterId + " of story " + storyId + ": " + comment);
                return "Comment added.";
            }
        }
        return "Chapter not found.";
    }
}


service / on new http:Listener(8080) {

    resource function get [string fileName]() returns http:Response|error {
        string path = "./" + fileName;
        string content = check io:fileReadString(path);
        http:Response res = new;
        // Simple MIME type detection
        if fileName.endsWith(".html") {
            res.setPayload(content);
            res.setHeader("Content-Type", "text/html");
        } else if fileName.endsWith(".js") {
            res.setPayload(content);
            res.setHeader("Content-Type", "application/javascript");
        } else if fileName.endsWith(".css") {
            res.setPayload(content);
            res.setHeader("Content-Type", "text/css");
        } else {
            res.setPayload(content);
        }
        return res;
    }
}
