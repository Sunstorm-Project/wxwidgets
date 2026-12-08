#include <wx/wx.h>

class HelloFrame : public wxFrame {
public:
    HelloFrame()
        : wxFrame(nullptr, wxID_ANY, wxT("Hello SPARC"),
                  wxDefaultPosition, wxSize(400, 300)) {
        wxPanel* panel = new wxPanel(this, wxID_ANY);
        new wxStaticText(panel, wxID_ANY,
                         wxT("wxWidgets on Solaris 7 / SPARC"),
                         wxPoint(20, 20));
    }
};

class HelloApp : public wxApp {
public:
    bool OnInit() override {
        (new HelloFrame())->Show();
        return true;
    }
};

wxIMPLEMENT_APP(HelloApp);
