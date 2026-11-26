/**
 * Agent action: returns the published Ascend Retail policy Knowledge articles
 * (Returns policy, Refund timelines, Final-sale items) so policy answers are grounded only in Knowledge.
 */
public without sharing class AR_SearchPolicyKnowledge {
    public static final String URL_PREFIX = 'ascend-retail-';

    public class Request {
        @InvocableVariable(
            label='Question'
            description='The shopper\'s policy question about returns, refunds or final-sale items.'
            required=true
        )
        public String question;
    }

    public class Response {
        @InvocableVariable(label='Article Count' description='Number of published policy articles returned.')
        public Decimal articleCount;

        @InvocableVariable(label='Articles' description='Title and full text of each published Ascend Retail policy article, most relevant first. Answer only from this text.')
        public String articles;
    }

    @InvocableMethod(
        label='Search Policy Knowledge'
        description='Returns the published Ascend Retail Knowledge articles about returns policy, refund timelines and final-sale items.'
    )
    public static List<Response> search(List<Request> requests) {
        String prefix = URL_PREFIX + '%';
        List<Knowledge__kav> published = [
            SELECT Title, Summary, FAQ_Answer__c, UrlName
            FROM Knowledge__kav
            WHERE PublishStatus = 'Online' AND Language = 'en_US' AND UrlName LIKE :prefix
            ORDER BY Title
        ];

        List<Response> responses = new List<Response>();
        for (Request req : requests) {
            responses.add(build(published, req.question));
        }
        return responses;
    }

    private static Response build(List<Knowledge__kav> published, String question) {
        Set<String> words = new Set<String>();
        for (String w : (question == null ? '' : question.toLowerCase()).split('[^a-z0-9-]+')) {
            if (w.length() > 3) {
                words.add(w);
            }
        }

        List<ScoredArticle> scored = new List<ScoredArticle>();
        for (Knowledge__kav a : published) {
            String body = String.isBlank(a.FAQ_Answer__c) ? '' : a.FAQ_Answer__c.stripHtmlTags();
            String haystack = (a.Title + ' ' + a.Summary + ' ' + body).toLowerCase();
            Integer score = 0;
            for (String w : words) {
                if (haystack.contains(w)) {
                    score++;
                }
            }
            scored.add(new ScoredArticle(a.Title, body, score));
        }
        scored.sort();

        List<String> parts = new List<String>();
        for (ScoredArticle s : scored) {
            parts.add('Article: ' + s.title + '\n' + s.body);
        }

        Response res = new Response();
        res.articleCount = scored.size();
        res.articles = scored.isEmpty()
            ? 'No published policy articles were found. Tell the shopper you do not have that information and offer to connect them with a person.'
            : String.join(parts, '\n\n');
        return res;
    }

    private class ScoredArticle implements Comparable {
        String title;
        String body;
        Integer score;

        ScoredArticle(String title, String body, Integer score) {
            this.title = title;
            this.body = body;
            this.score = score;
        }

        public Integer compareTo(Object other) {
            return ((ScoredArticle) other).score - score;
        }
    }
}
