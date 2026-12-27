# Authorities

## Adding new authorities

### Should an agency be added?

Not everything that the government considers to be a distinct agency is an
entity that people actually want to make requests to. It is very much a
subjective call, but always try and make the site most useful to the people who
use it. If there is a lot of unnecessary sub-division authorities for example,
requests will be more difficult to find in the site. Try to avoid this.
For example, the IT division or the head office of an agency are probably
just part of the agency itself for the purpose of information requests.

If a sub-department agency has a distinct office, its own website and
information request email address, and does stuff that people would want to make
requests about, it should probably be a distinct authority in Right to Know.

If in doubt, ask the team.

### Format of state name in authority names

For state authorities often the name of the state appears in the name of the authority.

On the [_Art Gallery of NSW_ website](http://www.artgallery.nsw.gov.au/about-us/) they refer to their own name in three different forms: _Art Gallery NSW_, _Art Gallery of New South Wales_, and _Art Gallery of NSW_. We're currently using [_Art Gallery of NSW_](https://www.righttoknow.org.au/body/agnsw) because it is commonly used, succinct, and searchable. Therefore if the name of the state is in the name of the authority, use the form they use or the form in most common use.

When you need to choose, use real acronyms (NSW, ACT, WA, SA, NT) but not contractions (use Victoria, Tasmania, and Queensland, not VIC, TAS, or QLD).

### Request email

When collecting the email address that requests to the authority are sent to, we need to find the
best address to deal with them directly. A specific address for the authority
isn't always available, especially when they exist within a bigger department.
This is the order of preference for the authority's request email:

1. Specific FOI address for sub-department agency (e.g.
   <foi@special_agency.gov.au>)
2. Specific address for sub-department agency at department (e.g.
   <special_agency@department.gov.au>)
3. Specific FOI address for department (e.g. <foi@department.gov.au>)
4. Generic address for department (e.g. <info@department.gov.au>)
5. Address for a specific person at the agency (e.g. <jane.zhang@dept.gov.au>)

A person's address is the absolute last resort.

### Public notes

You can add public notes about the authority. The notes are displayed on
the authority's page, as an excerpt in lists of authorities, and as a highlighted
notice when someone makes a request to the authority. They are covered in the site search.

The note could include important information about requesting from this
department, key terms people might use when searching for the agency, and a
basic description of the authority. For example:

> HomeStart was created by the South Australian Government in 1989,
> as a response to high interest rates and a lack of affordable home loan
> finance options. HomeStart was established as a statutory corporation under
> the Housing and Urban Development (Administrative Arrangements) Act 1995 and
> reports to the Minister for Housing and Urban Development.

### Short name

You can add an abbreviated version of the authority's name as its _short name_.
These are really useful because the common name for an agency might not be its
full formal name. For example, people commonly search "ABS" when looking for
the "Australian Bureau of Statistics".

It's very important to only add acronyms or abbreviations that people _really_ do use.
These are displayed on authority pages and lists of authorities, and having lots
of irrelevant short names adds unnecessary noise to the page.

### Removing an authority

Authorities that are defunct aren't actually removed from Right to Know.
Add the `defunct` tag to the authority and it will no longer be available for requests.
People can still find requests to the authority in search results and see all
the requests that were made to them while they were active.

## Jurisdictions

A unique aspect of Right to Know compared to other Alaveteli installations is
that we're in the process of supporting 9 different jurisdictions - Federal and
all the states and territories.

We have customisations in this theme to adjust the length of time authorities
have to respond to a request, the law names, and whether internal review is
offered, depending on what jurisdiction an authority is covered by. These
customisations rely on the use of Alaveteli's tags to work out what
jurisdiction an authority is covered by.

The table below shows what tag you need to use for each jurisdiction. Don't
forget to also add the appropriate category tag, described in the section
below, for the authority you're adding.

| Jurisdiction | Tag       |
| ------------ | --------- |
| Federal      | `federal` |
| ACT          | `ACT`     |
| NSW          | `NSW`     |
| NT           | `NT`      |
| QLD          | `QLD`     |
| SA           | `SA`      |
| TAS          | `TAS`     |
| VIC          | `VIC`     |
| WA           | `WA`      |

Victoria and the ACT have no internal review, so Right to Know doesn't offer
one for their authorities. The `no_internal_review` tag does the same for any
other authority. Until Right to Know runs an Alaveteli release that includes
[mysociety/alaveteli pull request 9777](https://github.com/mysociety/alaveteli/pull/9777),
this theme carries a backport of it (see `lib/no_internal_review_patches.rb`).

## Categories

Public authority categories are configured in the Alaveteli admin interface.
This is how we want Right to Know's categories organised:

### Federal

| Title                                   | Description                                                   | Tag                                       |
| --------------------------------------- | ------------------------------------------------------------- | ----------------------------------------- |
| Agriculture                             | part of the Agriculture portfolio                             | `agriculture`                             |
| Attorney-General                        | part of the Attorney-General portfolio                        | `attorney_general`                        |
| Communications                          | part of the Communications portfolio                          | `communications`                          |
| Defence                                 | part of the Defence portfolio                                 | `defence`                                 |
| Education and Training                  | part of the Education and Training portfolio                  | `education_and_training`                  |
| Employment                              | part of the Employment portfolio                              | `employment`                              |
| Environment                             | part of the Environment portfolio                             | `environment`                             |
| Finance                                 | part of the Finance portfolio                                 | `finance`                                 |
| Foreign Affairs and Trade               | part of the Foreign Affairs and Trade portfolio               | `foreign_affairs_and_trade`               |
| Health                                  | part of the Health portfolio                                  | `health`                                  |
| Immigration & Border Protection         | part of the Immigration & Border Protection portfolio         | `immigration_and_border_protection`       |
| Industry and Science                    | part of the Industry and Science portfolio                    | `industry_and_science`                    |
| Infrastructure and Regional Development | part of the Infrastructure and Regional Development portfolio | `infrastructure_and_regional_development` |
| Prime Minister                          | part of the Prime Minister portfolio                          | `prime_minister`                          |
| Social Services                         | part of the Social Services portfolio                         | `social_services`                         |
| Treasury                                | part of the Treasury portfolio                                | `treasury`                                |
| Veterans' Affairs                       | part of the Veterans' Affairs portfolio                       | `veterans_affairs`                        |
| All Federal authorities                 | a Federal authority                                           | `federal`                                 |

### State and Territory

| Title              | Description                    | Tag         |
| ------------------ | ------------------------------ | ----------- |
| ACT                | an ACT authority               | `ACT_state` |
| New South Wales    | a NSW authority                | `NSW_state` |
| Northern Territory | a Northern Territory authority | `NT_state`  |
| Queensland         | a Queensland authority         | `QLD_state` |
| South Australia    | a South Australian authority   | `SA_state`  |
| Tasmania           | a Tasmanian authority          | `TAS_state` |
| Victoria           | a Victorian authority          | `VIC_state` |
| Western Australia  | a Western Australian authority | `WA_state`  |

### Local

| Title              | Description                  | Tag           |
| ------------------ | ---------------------------- | ------------- |
| New South Wales    | a NSW Council                | `NSW_council` |
| Northern Territory | a Northern Territory Council | `NT_council`  |
| Queensland         | a Queensland Council         | `QLD_council` |
| South Australia    | a South Australian Council   | `SA_council`  |
| Tasmania           | a Tasmanian Council          | `TAS_council` |
| Victoria           | a Victorian Council          | `VIC_council` |
| Western Australia  | a Western Australian Council | `WA_council`  |

## Adding more jurisdictions

When adding authorities for jurisdictions we don't yet cover we need to:

- Update help and other text:
  - [https://www.righttoknow.org.au/help/unhappy#complaining](https://github.com/openaustralia/righttoknow/blob/338b2d26891b81f326fb5e4dda9a26861f01d2d5/lib/views/help/unhappy.html.erb#L58-L67)
  - [https://www.righttoknow.org.au/help/requesting#missing_body](https://github.com/openaustralia/righttoknow/blob/338b2d26891b81f326fb5e4dda9a26861f01d2d5/lib/views/help/requesting.html.erb#L59-L70)
  - [https://www.righttoknow.org.au/help/requesting#ico_help](https://github.com/openaustralia/righttoknow/blob/338b2d26891b81f326fb5e4dda9a26861f01d2d5/lib/views/help/requesting.html.erb#L265-L287)
  - [https://www.righttoknow.org.au/body/list/all](https://github.com/openaustralia/righttoknow/blob/338b2d26891b81f326fb5e4dda9a26861f01d2d5/lib/views/public_body/_list_sidebar_extra.html.erb#L1-L3)
- Check whether the jurisdiction has internal review, and if not, add it to
  `PublicBody#no_internal_review?` in `lib/model_patches.rb`
- Upload the new authorities (with the correct tags, see above)
- Add categories (see above)
